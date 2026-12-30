# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # The refusals of a call in a template of a method that the template itself
  # defines above it:
  #
  #     <% def row_height = 40 %>
  #     <div style="height: <%= row_height %>px">
  #
  # Action View compiles a template to a method of the view's class, so the
  # `def` runs when the view renders and gives that class the method. The
  # view then answers it on every later line. No signature says so, since the
  # method is there only once the line has run.
  #
  # So a refusal goes only where the text shows that the call finds the
  # method:
  #
  # - The `def` stands at the top of the template, in no branch and no block,
  #   ahead of the call.
  # - Each `def` of the name in any template takes what the call passes, since
  #   all templates give their methods to one class, and one that renders in
  #   between puts its own in place.
  # - Each block around the call runs on the view (ON_THE_VIEW, HELPERS).
  # - A call in the body of another such `def` runs when that one is called,
  #   which another template may do. So there both have to stand ahead of the
  #   first line that may run any other code (`still?`).
  #
  # A name that the template also spells as a symbol or a string, or that any
  # template undefines or defines by name, keeps its refusals.
  #
  # It is pure: the texts the checker read and the diagnostics in. It knows
  # Prism and nothing of Steep, files, or Rails.
  class TemplateDefs
    # @rbs @defs: Hash[Symbol, Array[Prism::DefNode]]
    # @rbs @pages: Pages
    # @rbs @calls: Hash[[Integer, Symbol], Array[bool]]
    # @rbs @view: String?
    # @rbs @first: Integer

    REFUSED = /\AType `([^`]+)` does not have method `([^`]+)`\z/ #: Regexp

    # The methods that run their block where it stands, and the helpers of
    # Action View that do, called on the view itself.
    ON_THE_VIEW = Parameters::ITERATORS.to_set(&:to_sym).freeze #: Set[Symbol]
    HELPERS = %i[button_to cache capture content_for content_tag form_for form_with link_to].to_set.freeze #: Set[Symbol]

    # The calls that define, undefine, or rename a method they are given the
    # name of.
    DEFINERS = /method\z|\Aattr/ #: Regexp

    # The nodes of a statement that runs no code of the app.
    STILL = [Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::StatementsNode, Prism::ParenthesesNode, Prism::ArgumentsNode,
             Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode,
             Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableReadNode].freeze #: Array[Class]

    # What the templates do to the methods of their view: each def, and each
    # name that a line takes away or defines by name.
    Pages = Data.define(
      :defs, #: Hash[Symbol, Array[Prism::DefNode]]
      :named #: Set[String]
    )

    # @rbs texts: Array[String] -- each template as the method of its view
    #: (Array[String]) -> Pages
    def self.pages(texts)
      nodes = texts.flat_map { |text| text.match?(/\b(?:def|undef|alias|attr\w*|\w*method)\b/) ? within(Trees.parse(text).value) : [] }
      naming = nodes.select do |node|
        case node
        when Prism::UndefNode, Prism::AliasMethodNode then true
        when Prism::CallNode then node.name.match?(DEFINERS)
        end
      end
      named = naming.flat_map { within(_1) }.filter_map { _1.unescaped.to_s if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      Pages.new(defs: nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }.group_by(&:name), named: named.to_set)
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.within(node) = [node, *node.compact_child_nodes.flat_map { within(_1) }]

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = diagnostic.id == "Ruby::NoMethod" && diagnostic.message.match?(REFUSED)

    # @rbs text: String -- the template as the method of its view
    # @rbs pages: Pages -- what every template does, this one among them
    #: (String, Pages) -> void
    def initialize(text, pages)
      @pages = pages
      @calls = Hash.new { |all, key| all[key] = [] }
      @defs = {}
      @first = text.bytesize
      statements = body(Trees.parse(text).value)
      own = statements.filter_map { _1 if _1.is_a?(Prism::DefNode) }.select { _1.receiver.nil? }
      return if own.empty?

      nodes = statements.flat_map { inside(_1) }
      spelled = nodes.flat_map { |node| node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? [node.unescaped.to_s] : [] }.to_set
      @defs = own.group_by(&:name).reject { |name, _| spelled.include?(name.to_s) || pages.named.include?(name.to_s) }
      @first = statements.find { |statement| !still?(statement) }&.location&.start_offset || @first
      holders = nodes.select { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::LambdaNode) || (_1.is_a?(Prism::CallNode) && _1.block.is_a?(Prism::BlockNode)) }
      nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }.each do |call|
        next unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

        place = call.message_loc || call.location
        @calls[[place.start_line, call.name]] << answered?(call, holders, own)
      end
    end

    # Whether the refusal, at its line of the text, is of such calls alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answers?(diagnostic)
      return false unless TemplateDefs.may?(diagnostic) && (found = diagnostic.message.match(REFUSED)) && found[1] == @view

      calls = @calls.fetch([diagnostic.line, found[2].to_s.to_sym]) { return false }
      calls.all?
    end

    private

    # The statements of the one method that the text holds, in the class of
    # the view.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def body(program)
      holder = program.is_a?(Prism::ProgramNode) ? program.statements.body.first : nil
      @view = holder.is_a?(Prism::ClassNode) ? holder.constant_path.slice : nil
      made = holder.is_a?(Prism::ClassNode) && (held = holder.body).is_a?(Prism::StatementsNode) ? held.body.first : nil
      made.is_a?(Prism::DefNode) && (lines = made.body).is_a?(Prism::StatementsNode) ? lines.body : []
    end

    # The node and all in it, but for what a class or a module written there
    # holds, whose self is no view.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def inside(node)
      return [] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)

      [node, *node.compact_child_nodes.flat_map { inside(_1) }]
    end

    # @rbs node: Prism::Node
    # @rbs holder: Prism::Node
    #: (Prism::Node, Prism::Node) -> bool
    def within?(node, holder)
      !node.equal?(holder) && node.location.start_offset >= holder.location.start_offset && node.location.end_offset <= holder.location.end_offset
    end

    # Whether a statement runs no code but its own: a def, text for the page,
    # and the locals that a render passed.
    # @rbs statement: Prism::Node
    #: (Prism::Node) -> bool
    def still?(statement)
      return true if statement.is_a?(Prism::DefNode)

      inside(statement).all? { |node| node.is_a?(Prism::CallNode) ? plain?(node) : STILL.any? { |kind| node.is_a?(kind) } }
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def plain?(call)
      on = call.receiver
      case call.name
      when :safe_append= then on.is_a?(Prism::InstanceVariableReadNode) && on.name == :@output_buffer
      when :freeze then on.is_a?(Prism::StringNode)
      when :local_assigns then on.nil?
      when :[] then on.is_a?(Prism::CallNode) && on.name == :local_assigns
      else false
      end
    end

    # Whether the view has the method when the call runs, and each def of the
    # name in any template takes what the call passes.
    # @rbs call: Prism::CallNode
    # @rbs holders: Array[Prism::Node] -- the defs, the lambdas, and the calls with a block
    # @rbs own: Array[Prism::DefNode]
    #: (Prism::CallNode, Array[Prism::Node], Array[Prism::DefNode]) -> bool
    def answered?(call, holders, own)
      defs = @defs[call.name] or return false
      return false unless @pages.defs.fetch(call.name, []).all? { takes?(_1, call) }

      around = [] #: Array[Prism::DefNode]
      holders.each do |holder|
        case holder
        when Prism::DefNode then around << holder if within?(call, holder)
        when Prism::CallNode then return false if (block = holder.block) && within?(call, block) && !on_the_view?(holder)
        else return false if within?(call, holder)
        end
      end
      ends = defs.map { _1.location.end_offset }.min or return false
      return ends <= call.location.start_offset if around.empty?

      holder = around.first or return false
      around.one? && own.include?(holder) && holder.location.end_offset <= @first && ends <= @first
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def on_the_view?(call) = ON_THE_VIEW.include?(call.name) || (call.receiver.nil? && HELPERS.include?(call.name))

    # Whether the text shows that the def takes the arguments of the call. A
    # splat shows nothing.
    # @rbs definition: Prism::DefNode
    # @rbs call: Prism::CallNode
    #: (Prism::DefNode, Prism::CallNode) -> bool
    def takes?(definition, call)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      return false if given.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      parameters = definition.parameters
      hash = given.last
      keys = [] #: Array[Symbol]
      if hash.is_a?(Prism::KeywordHashNode)
        given = given[0...-1] || []
        hash.elements.each do |pair|
          key = pair.is_a?(Prism::AssocNode) ? pair.key : nil
          return false unless key.is_a?(Prism::SymbolNode)

          keys << key.unescaped.to_s.to_sym
        end
      end
      return given.empty? && keys.empty? if parameters.nil?

      least = parameters.requireds.size + parameters.posts.size
      return false if given.size < least || (parameters.rest.nil? && given.size > least + parameters.optionals.size)

      required, optional = parameters.keywords.partition { _1.is_a?(Prism::RequiredKeywordParameterNode) }
      needed = required.map { _1.name } #: Array[Symbol]
      known = needed + optional.map { _1.name }
      (needed - keys).empty? && (parameters.keyword_rest.is_a?(Prism::KeywordRestParameterNode) || (keys - known).empty?)
    end
  end
end
