# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../specs"
require_relative "../trees"

module Sigfactory
  # The names that a block of a test reads and that only the object it runs on
  # answers. Four shapes, each settled by one text.
  #
  # A group of RSpec may leave a name to the groups in it:
  #
  #     context "a discount" do
  #       let(:order) { Order.new(percent: percent) }
  #
  #       context "of ten" do
  #         let(:percent) { 10 }
  #         it { expect(order.total).to eq 90 }
  #       end
  #     end
  #
  # The outer `let` runs only for an example, and every example here is in a
  # group that declares `percent`. One example without it, and the finding
  # stays, as it does where the text holds a call that may bring examples.
  #
  # And a module of the tests may set its test up when it is included:
  #
  #     def self.included(base)
  #       base.setup { stock_the_shelf }
  #     end
  #
  # The block runs on the test, which has the module's own methods.
  #
  # An example may say its own type, and RSpec puts the modules of that type
  # into the one object it runs on:
  #
  #     it "sends an old address on", type: :request do
  #       get "/old"
  #       expect(response).to redirect_to("/new")
  #     end
  #
  # And a group of rspec-rails under `spec/routing` hands `url_for` to the
  # routes of the app.
  #
  # It is pure: a text and a diagnostic in. It knows Prism, the names of
  # RSpec's, rspec-rails', and Active Support's calls, and nothing of Steep or files.
  class TestBlocks
    GROUP = /\AType `::Sigfactory::Specs::Group\w+` does not have method `(\w+)`/ #: Regexp
    MODULE = /\AType `singleton\(::([\w:]+)\)` does not have method `(\w+[?!]?)`/ #: Regexp

    GROUPS = %i[context describe feature].to_set.freeze #: Set[Symbol]
    HELPERS = %i[let let! subject subject!].to_set.freeze #: Set[Symbol]
    HOOKS = %i[before after around].to_set.freeze #: Set[Symbol]

    # The arguments of a hook that runs once for each example.
    EACH = %i[each example].to_set.freeze #: Set[Symbol]

    EXAMPLES = %i[it specify example scenario].to_set.freeze #: Set[Symbol]

    # What rspec-rails gives an example of a request, and no group of
    # another type.
    REQUEST = %w[
      get post put patch delete head follow_redirect! response request session cookies headers path status controller redirect_to render_template have_rendered assert_response
      assert_redirected_to
    ].to_set.freeze #: Set[String]

    SETUPS = %i[setup teardown].to_set.freeze #: Set[Symbol]

    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::ProgramNode]

    # @rbs &text: (String) -> String?
    #: () { (String) -> String? } -> void
    def initialize(&text)
      @text = text
      @trees = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def answered?(diagnostic)
      return false unless diagnostic.id == "Ruby::NoMethod"

      if (said = GROUP.match(diagnostic.message))
        way = way(diagnostic, said[1].to_s) or return false
        nested?(way, said[1].to_s) || request?(way, said[1].to_s) || (said[1] == "url_for" && routing?(way, diagnostic.path))
      elsif (said = MODULE.match(diagnostic.message))
        way = way(diagnostic, said[2].to_s) or return false
        included?(way, said[1].to_s, said[2].to_s)
      else false
      end
    end

    private

    # The nodes from the file down to the call that the diagnostic refuses,
    # where it has no receiver.
    # @rbs diagnostic: Diagnostic
    # @rbs name: String
    #: (Diagnostic, String) -> Array[Prism::Node]?
    def way(diagnostic, name)
      program = @trees[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      down(program) do |node|
        place = node.location
        node.is_a?(Prism::CallNode) && node.receiver.nil? && node.name.to_s == name && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
      end
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> bool
    #: (Prism::Node) { (Prism::Node) -> bool } -> Array[Prism::Node]?
    def down(node, &block)
      return [node] if yield node

      node.compact_child_nodes.each do |child|
        found = down(child, &block)
        return [node, *found] if found
      end
      nil
    end

    # Whether the call is of an example that says that it is a request.
    # @rbs way: Array[Prism::Node]
    # @rbs name: String
    #: (Array[Prism::Node], String) -> bool
    def request?(way, name)
      return false unless REQUEST.include?(name)

      at = way.rindex { group?(_1) } or return false
      example = way[at + 3]
      example.is_a?(Prism::CallNode) && EXAMPLES.include?(example.name) && example.receiver.nil? && Specs.type(example.arguments) == "request" && way[at + 4].is_a?(Prism::BlockNode)
    end

    # Whether the call is in a group that has its type from its folder.
    # @rbs way: Array[Prism::Node]
    # @rbs path: String
    #: (Array[Prism::Node], String) -> bool
    def routing?(way, path)
      calls = way.filter_map { _1 if _1.is_a?(Prism::CallNode) }.select { group?(_1) }
      path.start_with?("spec/routing/") && calls.any? && calls.all? { Specs.missing_type?(_1.arguments) }
    end

    # Whether each example that can run the call is in a group that declares
    # the name.
    # @rbs way: Array[Prism::Node]
    # @rbs name: String
    #: (Array[Prism::Node], String) -> bool
    def nested?(way, name)
      call = way.last
      return false unless call.is_a?(Prism::CallNode) && call.arguments.nil? && call.block.nil?

      at = way.rindex { group?(_1) } or return false
      group = way.fetch(at)
      # The group, its block, the statements, and the one that holds the call.
      runs = way[at + 3]
      return false unless runs && (runs.is_a?(Prism::DefNode) || (runs.is_a?(Prism::CallNode) && helper?(runs)))

      !declares?(group, name) && reached?(group, name)
    end

    # Whether no example of the group stands outside the groups in it that
    # declare the name.
    # @rbs group: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def reached?(group, name)
      within = 0
      statements(group).all? do |node|
        next true if node.is_a?(Prism::DefNode) || (node.is_a?(Prism::CallNode) && helper?(node))
        next false unless group?(node)

        within += 1
        declares?(node, name) || reached?(node, name)
      end && within.positive?
    end

    # @rbs group: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def declares?(group, name)
      statements(group).any? do |node|
        case node
        when Prism::DefNode then node.receiver.nil? && node.name.to_s == name
        when Prism::CallNode
          given = node.arguments&.arguments&.first
          HELPERS.include?(node.name) && node.receiver.nil? && given.is_a?(Prism::SymbolNode) && given.unescaped == name && !node.block.nil?
        else false
        end
      end
    end

    # Whether the statement runs a block for each example and brings none.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def helper?(node)
      return false unless node.receiver.nil? && node.block.is_a?(Prism::BlockNode)
      return true if HELPERS.include?(node.name)

      HOOKS.include?(node.name) && (node.arguments&.arguments || []).all? { _1.is_a?(Prism::SymbolNode) && EACH.include?(_1.unescaped.to_sym) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def group?(node)
      return false unless node.is_a?(Prism::CallNode) && GROUPS.include?(node.name) && node.block.is_a?(Prism::BlockNode)

      receiver = node.receiver
      receiver.nil? || (receiver.is_a?(Prism::ConstantReadNode) && receiver.name == :RSpec)
    end

    # @rbs group: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def statements(group)
      block = group.block if group.is_a?(Prism::CallNode)
      body = block.body if block.is_a?(Prism::BlockNode)
      body.is_a?(Prism::StatementsNode) ? body.body : []
    end

    # Whether the call is in a block that `self.included(base)` of the module
    # gives to `base.setup`, and the module defines the name.
    # @rbs way: Array[Prism::Node]
    # @rbs owner: String
    # @rbs name: String
    #: (Array[Prism::Node], String, String) -> bool
    def included?(way, owner, name)
      at = way.rindex { _1.is_a?(Prism::DefNode) } or return false
      hook = way.fetch(at)
      return false unless hook.is_a?(Prism::DefNode) && hook.name == :included && hook.receiver.is_a?(Prism::SelfNode)

      base = hook.parameters&.requireds&.first
      blocks = way.drop(at).each_cons(2).select { |_, child| child.is_a?(Prism::BlockNode) }.map(&:first)
      setup = blocks.first
      return false unless base.is_a?(Prism::RequiredParameterNode) && blocks.one? && setup.is_a?(Prism::CallNode) && SETUPS.include?(setup.name)

      receiver = setup.receiver
      return false unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == base.name

      around = way.take(at).select { _1.is_a?(Prism::ModuleNode) || _1.is_a?(Prism::ClassNode) }
      written = around.map { |node| node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode) ? node.constant_path.slice : "" }.join("::").delete_prefix("::")
      last = around.last
      body = last.body if last.is_a?(Prism::ModuleNode)
      written == owner && body.is_a?(Prism::StatementsNode) && body.body.any? { _1.is_a?(Prism::DefNode) && _1.receiver.nil? && _1.name.to_s == name }
    end
  end
end
