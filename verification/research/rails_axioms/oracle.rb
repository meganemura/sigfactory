# frozen_string_literal: true

# Types for the library methods that the target apps call and sigfactory gives
# no type: what a person who read the library's documentation would write. They
# are not checked, and some are only plausible. They show how far the inference
# would get if such axioms were there, and they never become types of the gem.
#
#   Oracle.new("rails", facts).patch(files)  => the signature files with them
#
# The arms stand on each other: `rails` has the methods of Rails' own gems,
# `all` the ones of other gems too, and `outside` also gives each value that
# comes from outside the app (a parameter of a request, parsed JSON) the union
# of what it can be.
class Oracle
  RAILS = %w[actioncable actionmailbox actionmailer actionpack actiontext actionview activejob activemodel activerecord activestorage activesupport railties].freeze
  ARMS = %w[rails all outside].freeze
  DEF = /\A(\s*(?:%a\{[^}]*\} )*(?:(?:private|public) )?def (self\??\.)?([^\s:]+|`[^`]+`): )(.*)/
  OPEN = /-> untyped(?=\s*(?:\||$))/
  HEAD = /\A(\s*)(?:class|module|interface) (?:::)?([\w:]+)/

  # name => [[a pattern of the owner, the type]...]: a type that opens with a
  # parenthesis or a bracket replaces the method, another one only stands in
  # for each `untyped` that an overload returns.
  TABLE = Hash.new { |hash, name| hash[name] = [] }
  def self.type(arm, owner, names, type) = names.split.each { TABLE[_1] << [ARMS.index(arm), owner, type] }

  # @rbs arm: String
  # @rbs known: ^(String) -> bool -- whether a signature of a library declares the class
  def initialize(arm, facts, known: ->(name) { STANDARD.include?(name) })
    @known = known
    @arm = ARMS.index(arm) or raise ArgumentError, "no arm #{arm}"
    # The facts of a run also hold the classes of the libraries among the
    # namespaces, and the ones on disk the app's alone.
    @apps = JSON.parse(File.read(".sigfactory/facts.json"))["namespaces"].to_set { _1["name"] }
    @facts = facts
  end

  attr_reader :used

  def patch(files)
    @used = Hash.new(0)
    declared = files.values.flat_map { |text| text.scan(/^(?:class|module) ::([\w:]+)/).flatten }.to_set
    out = files.transform_values { |text| text.include?("untyped") ? patched(text) : text }
    more = added(declared)
    out["_oracle.rbs"] = "#{Sigfactory::Signatures::HEADER}#{more}" unless more.empty?
    out
  end

  private

  def type_of(owner, name)
    TABLE.fetch(name, nil)&.find { |arm, pattern, _| arm <= @arm && pattern.match?(owner) }&.last
  end

  def patched(text)
    around = []
    owner = nil
    lines = text.lines
    out = []
    while (line = lines.shift)
      if (head = line.match(HEAD))
        around.pop while around.any? && around.last.first >= head[1].size
        owner = [around.last&.last, head[2]].compact.join("::")
        around << [head[1].size, owner]
      end
      found = line.match(DEF)
      rest = []
      rest << lines.shift while found && lines.first&.match?(/^\s+\|/)
      name = found && found[3].delete("`")
      type = found && type_for(owner, name, line + rest.join)
      next out.push(line, *rest) unless type

      @used["#{owner}#{found[2] ? "." : "#"}#{name}"] += 1
      type = type.gsub("%{model}", owner[/\A(.*)::ActiveRecord_/, 1] || "ActiveRecord::Base")
      if type.start_with?("(", "[") && type.include?("->")
        out << "#{found[1]}#{type}\n"
      else
        out.concat([line, *rest].map { _1.gsub(OPEN) { "-> #{type}" } })
      end
    end
    out.join
  end

  def type_for(owner, name, text)
    return unless text.match?(OPEN)
    @apps.include?(owner) ? made(owner, name) : type_of(owner, name)
  end

  # Classes that the types name and no signature declares, and the reader by
  # name (`order[:note]`) that each model has by its table.
  def added(declared)
    text = +""
    NEW.each { |name, (arm, body)| text << body if ARMS.index(arm) <= @arm && !declared.include?(name) && !@known.call(name) }
    known = declared | text.scan(/^class ::([\w:]+)/).flatten
    wanted = TABLE.values.flatten(1).filter_map { |arm, _, type| type if arm <= @arm }.push(text).flat_map { _1.scan(/::([A-Z]\w*(?:::[A-Z]\w*)*)/).flatten }.uniq
    (wanted - ["ActiveRecord_Relation"]).each do |name|
      path = name.split("::")
      (1..path.size).map { path.first(_1).join("::") }.each do |part|
        next if known.include?(part) || @known.call(part)

        text << "#{part == name ? "class" : "module"} ::#{part}\nend\n"
        known |= [part]
      end
    end
    @facts.models.each { |model| text << by_name(model) }
    text
  end

  STANDARD = %w[Object String Symbol Integer Float Array Hash Module Time Date DateTime StringIO Tempfile Pathname Enumerator Kernel URI Net Logger].freeze

  def by_name(model)
    rows = model.attributes.filter_map do |one|
      type = one.reads
      next if type.nil? || type == "untyped" || !one.name.match?(/\A[a-z_]\w*\z/)

      type = one.null && !type.end_with?("?") ? "(#{type})?" : "(#{type})"
      "(:#{one.name} | \"#{one.name}\") -> #{type}"
    end
    return "" if rows.empty?

    all = [*rows, "(untyped) -> untyped"].join("\n    | ")
    "class ::#{model.name}\n#{%w[[] read_attribute].map { "  def #{_1}: #{all}\n" }.join}end\n"
  end

  def listed(constant)
    Dir["app/models/**/*.rb"].map { File.read(_1)[/\b#{constant[/\w+\z/]} = %w\[([^\]]*)\]/, 1] }.compact.first.to_s.split
  end

  # What a macro of Rails makes in a class of the app itself: the reader of an
  # attachment, and an attribute of CurrentAttributes that is named after a
  # model.
  def made(owner, name)
    @attachments ||= Dir["app/**/*.rb"].flat_map { File.read(_1).scan(/has_one_attached :(\w+)/).flatten }.to_set
    return "::ActiveStorage::Attached::One" if @facts.models.any? { _1.name == owner } && @attachments.include?(name)

    @delegated ||= Dir["app/models/**/*.rb"].flat_map { File.read(_1).scan(/delegated_type :(\w+), types: (?:%w\[([^\]]*)\]|([\w:]+))/) }.to_h { |role, list, constant| [role, list ? list.split : listed(constant)] }
    if @facts.models.any? { _1.name == owner } && (kinds = @delegated[name])&.any?
      return "(#{kinds.map { "::#{_1}" }.join(" | ")})"
    end

    @current ||= Dir["app/models/**/*.rb"].map { File.read(_1) }.grep(/CurrentAttributes/).flat_map { |text| text.scan(/^\s*attribute (.*)/).flatten.flat_map { _1.scan(/:(\w+)/).flatten } }.to_set
    model = name.split("_").map(&:capitalize).join
    "::#{model}?" if owner.start_with?("Current") && @current.include?(name) && @facts.models.any? { _1.name == model }
  end

  NEW = {} # rubocop:disable Style/MutableConstant
  def self.declare(arm, name, body) = NEW[name] = [arm, body]
end
require_relative "oracle_types"
