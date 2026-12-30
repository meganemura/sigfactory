# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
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
  # So a refusal goes only where the line shows both: the `def` stands at the
  # top of the template, in no branch and no block, ahead of the call, and it
  # takes what the call passes. A call in the body of another such `def` runs
  # when that one is called, so there the method has to stand ahead of the
  # first line that calls any of them. A name that the template also spells as
  # a symbol or a string, as `undef` does, may be taken away, changed, or
  # called unseen, and keeps its refusals.
  #
  # It is pure: the text the checker read and the diagnostics in. It knows
  # Prism and nothing of Steep, files, or Rails.
  class TemplateDefs
    # @rbs @defs: Hash[Symbol, Array[Prism::DefNode]]
    # @rbs @calls: Hash[[Integer, Symbol], Array[bool]]
    # @rbs @view: String?
    # @rbs @first: Integer
    # @rbs @every: Array[Prism::DefNode]

    REFUSED = /\AType `([^`]+)` does not have method `([^`]+)`\z/ #: Regexp

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.may?(diagnostic) = diagnostic.id == "Ruby::NoMethod" && diagnostic.message.match?(REFUSED)

    # @rbs text: String -- the template as the method of its view
    #: (String) -> void
    def initialize(text)
      @calls = Hash.new { |all, key| all[key] = [] }
      @defs = {}
      @every = []
      @first = text.bytesize
      statements = body(Trees.parse(text).value)
      own = statements.filter_map { _1 if _1.is_a?(Prism::DefNode) }.select { _1.receiver.nil? }
      return if own.empty?

      nodes = statements.flat_map { inside(_1) }
      @every = nodes.filter_map { _1 if _1.is_a?(Prism::DefNode) }
      spelled = nodes.flat_map { |node| node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? [node.unescaped.to_s] : [] }.to_set
      @defs = own.group_by(&:name).reject { |name, _| spelled.include?(name.to_s) }
      named = nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }.select { |call| @defs.key?(call.name) && own.none? { within?(call, _1) } }
      @first = named.map { _1.location.start_offset }.min || @first
      nodes.filter_map { _1 if _1.is_a?(Prism::CallNode) }.each do |call|
        next unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

        place = call.message_loc || call.location
        @calls[[place.start_line, call.name]] << answered?(call, @every.select { within?(call, _1) }, own)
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

    # Whether the view has the method when the call runs, and each def of the
    # name in the template takes what the call passes.
    # @rbs call: Prism::CallNode
    # @rbs around: Array[Prism::DefNode]
    # @rbs own: Array[Prism::DefNode]
    #: (Prism::CallNode, Array[Prism::DefNode], Array[Prism::DefNode]) -> bool
    def answered?(call, around, own)
      defs = @defs[call.name] or return false
      return false unless @every.select { _1.name == call.name }.all? { takes?(_1, call) }

      ends = defs.map { _1.location.end_offset }.min or return false
      return ends <= call.location.start_offset if around.empty?

      holder = around.first or return false
      around.one? && own.include?(holder) && @defs.key?(holder.name) && ends <= @first
    end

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
