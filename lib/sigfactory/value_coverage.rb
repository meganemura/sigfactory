# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require_relative "interface_only"
require_relative "stats"

module Sigfactory
  # Pure: every place of the code that makes, reads, or binds a value, with
  # the type the checker has there, in, how many have a type out, as
  # `sigfactory stats` prints it. The checker lists the places from the text
  # alone, so one that it skipped is counted too. TypeBreakdown counts the
  # declarations: a method's result, a parameter, an instance variable. It
  # knows neither a checker nor files.
  module ValueCoverage
    Place = Data.define(
      :kind, #: String
      :state, #: String
      :type #: String?
    )

    CLASS_NAME = "class_name" #: String

    # The text alone says what these are, so counting them would raise the
    # share and say nothing of the code. They are shown beside it.
    APART = { CLASS_NAME => "names of classes", "literal" => "literals", "collection_literal" => "lists, hashes, and ranges", "lambda_literal" => "lambdas" }.freeze #: Hash[String, String]

    # The words of each kind, in the order they are printed. A kind that is
    # not here, as a newer checker may give, is counted and goes by its name.
    KINDS = {
      "call" => "calls", "local_read" => "reads of locals", "instance_variable_read" => "reads of instance variables",
      "global_read" => "reads of globals", "constant" => "other constants", "self" => "self",
      "parameter" => "parameters", "block_parameter" => "parameters of blocks", "binding" => "names bound by a pattern or a list",
      "operator_write" => "writes such as ||=", "other" => "others"
    }.freeze #: Hash[String, String]

    # A state that is not here is counted as one the checker did not check.
    STATES = %w[typed interface partial untyped void unchecked].freeze #: Array[String]

    UNSUPPORTED = "needs scarp 0.4.11 or later" #: String

    # @rbs files: Hash[String, Array[Place]?]? -- nil for a file that could not be read, and for all where the checker lists no places
    # @rbs templates: Integer -- how many templates the count leaves out
    #: (Hash[String, Array[Place]?]?, ?templates: Integer) -> Hash[String, untyped]
    def self.measure(files, templates: 0)
      return { "typed" => nil, "total" => nil, "percentage" => nil, "reason" => UNSUPPORTED } unless files

      rows = {} #: Hash[String, Hash[String, Integer]]
      files.each_value do |places|
        places&.each { |place| (rows[kind(place)] ||= STATES.to_h { [_1, 0] })[state(place)] += 1 }
      end
      apart = rows.select { |kind, _| APART.key?(kind) }
      counted = rows.except(*APART.keys)
      share = share(counted.values)
      share.merge(
        "reason" => share["total"].zero? ? "no places in these files" : nil,
        "files" => files.size,
        "unread" => files.select { |_, places| places.nil? }.keys.sort,
        "templates_left_out" => templates,
        "kinds" => counted.sort_by { |kind, _| KINDS.keys.index(kind) || KINDS.size }.to_h,
        "apart" => apart.sort_by { |kind, _| APART.keys.index(kind) || 0 }.to_h,
        "with_class_names" => share(rows.except(*APART.keys - [CLASS_NAME]).values),
        "without_constants" => share(counted.except("constant").values)
      )
    end

    # @rbs report: Hash[String, untyped]
    #: (Hash[String, untyped]) -> String
    def self.table(report)
      lines = ["Value coverage: #{ratio(report)}"]
      if report.key?("kinds")
        report["kinds"].each { |kind, row| lines << "  #{KINDS.fetch(kind, kind)}: #{words(row)}" }
        lines << "  with the names of classes: #{ratio(report["with_class_names"])}; without any constant: #{ratio(report["without_constants"])}" if report["percentage"]
        report["apart"].each { |kind, row| lines << "  not in the share, #{APART.fetch(kind)}: #{words(row)}" }
        unread = report["unread"]
        lines << "  not read, so not counted: #{unread.join(", ")}" unless unread.empty?
        count = report["templates_left_out"]
        lines << "  not counted: #{count} #{count == 1 ? "template" : "templates"}" if count.positive?
      end
      "#{lines.join("\n")}\n"
    end

    # The name of a class or a module is the constant whose value is that
    # very class.
    # @rbs place: Place
    #: (Place) -> String
    def self.kind(place) = place.kind == "constant" && place.type.to_s.start_with?("singleton(") ? CLASS_NAME : place.kind
    private_class_method :kind

    # An interface names methods and no class, whoever wrote it, so a type that
    # holds one, as `Integer | _ToInt`, is not counted as typed. A literal is
    # what its text says, also where its place asks for an interface.
    # @rbs place: Place
    #: (Place) -> String
    def self.state(place)
      return "interface" if place.state == "typed" && place.kind != "literal" && interface?(place.type.to_s)

      STATES.include?(place.state) ? place.state : "unchecked"
    end
    private_class_method :state

    # A text that RBS does not read, as a checker may print a type variable,
    # is judged by the name alone.
    # @rbs text: String
    #: (String) -> bool
    def self.interface?(text)
      return false unless InterfaceOnly.any?(text)

      type = RBS::Parser.parse_type(text)
      type.nil? || holds_interface?(type)
    rescue RBS::ParsingError
      true
    end
    private_class_method :interface?

    # `Order & _Unsaved` is an Order, so the interface takes nothing away
    # there. `Object & _Reads` still names no class to speak of.
    # @rbs type: untyped
    #: (untyped) -> bool
    def self.holds_interface?(type)
      return true if type.is_a?(RBS::Types::Interface)
      if type.is_a?(RBS::Types::Intersection)
        named = type.types.select { _1.is_a?(RBS::Types::ClassInstance) && !%w[Object BasicObject Kernel].include?(_1.name.name.to_s) }
        return named.all? { holds_interface?(_1) } unless named.empty?
      end

      type.each_type.any? { holds_interface?(_1) }
    end
    private_class_method :holds_interface?

    # Rounded down, so 100 means every place.
    # @rbs rows: Array[Hash[String, Integer]]
    #: (Array[Hash[String, Integer]]) -> Hash[String, untyped]
    def self.share(rows)
      typed = rows.sum { _1.fetch("typed") }
      total = rows.sum { _1.values.sum }
      { "typed" => typed, "total" => total, "percentage" => total.zero? ? nil : typed * 10_000 / total / 100.0 }
    end
    private_class_method :share

    # @rbs row: Hash[String, untyped]
    #: (Hash[String, untyped]) -> String
    def self.ratio(row) = Stats.format_ratio(row["typed"], row["total"], row["percentage"], row["reason"], "places")
    private_class_method :ratio

    # @rbs row: Hash[String, Integer]
    #: (Hash[String, Integer]) -> String
    def self.words(row) = row.reject { |state, count| count.zero? && state != "typed" }.map { |state, count| "#{count} #{state}" }.join(", ")
    private_class_method :words
  end
end
