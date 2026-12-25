# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The methods a file gets by its own `require_relative`: a script of the app
  # may open a class of Ruby's own, and the test of the script loads it.
  #
  #     require_relative "../script/print_labels"
  #
  #     "Tea".boxed
  #
  # The booted app never loads the script, so no signature declares `boxed`,
  # and the same call in app/ fails when it runs. In the file that loads the
  # script, below the line that does, it is no finding.
  #
  # Only what the texts say for sure counts. The `require_relative` stands at
  # the top of the file and names its file whole. That file opens the class at
  # its top, after nothing but requires and other definitions, and the class's
  # body holds only defs and constants, so each def is public and is there
  # when the line returns. The call gives the def as many arguments as it
  # takes. A text of the app that takes a method away, whichever, keeps every
  # finding.
  #
  # It is pure: the texts and a diagnostic in. It knows Prism and nothing of
  # Steep or files.
  class LoadedMethods
    REFUSED = /\AType `::([A-Z]\w*)` does not have method `(\w+[?!]?)`/ #: Regexp

    # What takes a method away, or answers `require_relative` in Ruby's place.
    CHANGES = /\bundef\b(?!:)|undef_method|remove_method|def\s+(?:self\.)?require_relative/ #: Regexp

    # @rbs @text: ^(String) -> String?
    # @rbs @texts: ^() -> Hash[String, String]
    # @rbs @changed: bool?
    # @rbs @read: Hash[String, [Prism::ProgramNode, Array[[Integer, String]]]]

    # texts gives the text of every file of the app, asked for only where a
    # file has a method to settle, and text gives one by its path.
    # @rbs texts: ^() -> Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (^() -> Hash[String, String]) { (String) -> String? } -> void
    def initialize(texts, &text)
      @texts = texts
      @text = text
      @changed = nil
      @read = {}
    end

    # Whether the diagnostic is of a call of a method that a file loaded
    # above it adds to the receiver's class.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def brought?(diagnostic)
      return false unless diagnostic.id == "Ruby::NoMethod" && (said = REFUSED.match(diagnostic.message))

      program, loads = @read[diagnostic.path] ||= read(diagnostic.path)
      above = loads.select { |line, _| line < diagnostic.line }
      return false if above.empty?

      call = program.breadth_first_search { |node| node.is_a?(Prism::CallNode) && node.name.to_s == said[2] && at?(node, diagnostic) }
      return false unless call.is_a?(Prism::CallNode)

      above.any? { |_, path| (added = added(path, said[1].to_s, said[2].to_s)) && takes?(added, call) } && !changed?
    end

    private

    #: () -> bool
    def changed?
      changed = @changed
      return changed unless changed.nil?

      @changed = @texts.call.each_value.any? { CHANGES.match?(_1) }
    end

    # @rbs node: Prism::CallNode
    # @rbs diagnostic: Diagnostic
    #: (Prism::CallNode, Diagnostic) -> bool
    def at?(node, diagnostic)
      name = node.message_loc
      !name.nil? && name.start_line == diagnostic.line && name.start_character_column == diagnostic.column
    end

    # The file's tree and the files it loads at its top, each with the line.
    # @rbs path: String
    #: (String) -> [Prism::ProgramNode, Array[[Integer, String]]]
    def read(path)
      program = Trees.parse(@text.call(path) || "").value
      loads = program.statements.body.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :require_relative && node.receiver.nil?

        name, *more = node.arguments&.arguments || [] #: Array[Prism::Node]
        next unless name.is_a?(Prism::StringNode) && more.empty?

        found = File.expand_path(name.unescaped, "/#{File.dirname(path)}").delete_prefix("/")
        [node.location.start_line, found.end_with?(".rb") ? found : "#{found}.rb"] #: [Integer, String]
      end
      [program, loads]
    end

    # The def that a file adds to a class for sure.
    # @rbs path: String
    # @rbs owner: String
    # @rbs name: String
    #: (String, String, String) -> Prism::DefNode?
    def added(path, owner, name)
      text = @text.call(path) or return
      parsed = Trees.parse(text)
      return unless parsed.success?

      parsed.value.statements.body.each do |node|
        case node
        when Prism::ClassNode
          body = node.body
          next unless (constant = node.constant_path).is_a?(Prism::ConstantReadNode) && constant.name.to_s == owner && body.is_a?(Prism::StatementsNode)
          next unless body.body.all? { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::ConstantWriteNode) }

          found = body.body.reverse.find { _1.is_a?(Prism::DefNode) && _1.receiver.nil? && _1.name.to_s == name }
          return found if found.is_a?(Prism::DefNode)
        when Prism::ModuleNode, Prism::DefNode, Prism::ConstantWriteNode then next
        when Prism::CallNode then return unless node.receiver.nil? && %i[require require_relative].include?(node.name)
        else return
        end
      end
      nil
    end

    # Whether the def takes as many arguments as the call gives. Only ones by
    # position are counted, so a call or a def with others is not known.
    # @rbs added: Prism::DefNode
    # @rbs call: Prism::CallNode
    #: (Prism::DefNode, Prism::CallNode) -> bool
    def takes?(added, call)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      return false if given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      parameters = added.parameters
      return given.empty? unless parameters
      return false if parameters.keywords.any? || parameters.keyword_rest || parameters.rest

      needed = parameters.requireds.size + parameters.posts.size
      given.size.between?(needed, needed + parameters.optionals.size)
    end
  end
end
