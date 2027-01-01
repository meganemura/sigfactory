# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outline"
require_relative "../redefined"
require_relative "../trees"

module Sigfactory
  # Says where a spec gives the view that RSpec's `helper` hands it more than
  # the booted app shows: the helpers of the view class are known, and a spec
  # may put a method on that one view, as `helper.extend(Badges)` and
  # `def helper.viewer = user` do, or a module on its group, as `helper Badges`
  # in the body of a group does. A type that leaves such a method out would
  # refuse a call that works.
  #
  # No type is wrong where such a place is missed: the view is still of the
  # class, and a call on it is refused that the spec made work. So it reads the
  # calls written on the view, and not what a method does that is given the
  # view. A stub of a method that the view has changes no name, so a stub counts
  # only where the same file calls the stubbed name on the view.
  #
  # A module that answers a name nearer than the booted app shows gives another
  # value, so those are read in every text. A spec that makes ApplicationHelper
  # gives RSpec one to put on the view. A spec that hands a class a helper hands
  # it to the view where the class is a base of the view's controller. And the
  # app may choose the helpers of the test process alone, in the file of an
  # environment or under a condition.
  #
  # Pure: texts in, the first such place out. It knows Prism and nothing of
  # files, Rails, or Steep.
  module TestedViews
    # The calls of a spec that give the view, by RSpec's name and Action
    # View's two.
    VIEWS = %i[helper view _view].freeze #: Array[Symbol]

    # The calls on an object that give it methods, or hand out what does.
    OPENS = %i[extend singleton_class class define_singleton_method instance_eval instance_exec class_eval class_exec instance_variable_set
      send __send__ public_send method tap then yield_self itself].freeze #: Array[Symbol]

    # The calls of Action View's test class that add to the helpers of every
    # view of the group, or of a controller's class that add to its views.
    ADDS = %i[helper helper_method helper_attr include_helper_modules! helper_class].freeze #: Array[Symbol]

    # The calls that change which helpers the views of a class have, with no
    # argument or with one.
    CHOOSES = %i[clear_helpers include_all_helpers= helpers_path=].freeze #: Array[Symbol]
    CHOICES = /\b(?:clear_helpers|include_all_helpers|helpers_path|helper|helper_method)\b/ #: Regexp

    # The helper that RSpec puts on the view where a constant of the name is.
    APPLICATION = :ApplicationHelper #: Symbol

    # What runs its parts, or leaves them out, by a value.
    CONDITIONS = [Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::AndNode, Prism::OrNode, Prism::RescueNode].freeze #: Array[Class]

    # What takes the view to stub a method of it.
    STUBS = %i[allow expect allow_any_instance_of expect_any_instance_of].freeze #: Array[Symbol]
    RECEIVES = %i[receive receive_messages receive_message_chain].freeze #: Array[Symbol]

    # The test itself is a receiver of helper methods. Calling one on
    # implicit self can change @view even when the view never escapes.
    TEST_CALLS = %i[test private protected public view skip file_fixture fixture_file_upload
      assert assert_equal assert_match assert_no_match assert_includes assert_empty assert_no_queries_match].freeze #: Array[Symbol]

    # Rails and Minitest run these on the test without a call in its body.
    # The included helper can supply one of them before the test reads view.
    TEST_HOOKS = %w[before_setup setup after_setup before_teardown teardown after_teardown
      setup_fixtures teardown_fixtures run_callbacks run_test capture_exceptions time_it with_info_handler].freeze #: Array[String]

    # A test case gets its own helpers on the singleton class of its
    # view. Only describe the view where the test calls those helpers
    # directly. An escaped view could answer more names than that type.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String], ?Array[String], ?Array[Redefined::Definition]) -> Hash[String, String]
    def self.direct_tests(texts, fixtures = [], definitions = Redefined.definitions(texts))
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        next unless path.start_with?("test/") && text.include?("ActionView::TestCase") && text.include?("view")

        tree = Trees.parse(text).value
        tree.statements.body.each do |node|
          next unless node.is_a?(Prism::ClassNode) && node.superclass&.slice == "ActionView::TestCase"
          next unless node.constant_path.is_a?(Prism::ConstantReadNode)

          name = node.constant_path.slice
          next unless texts.values.sum { _1.scan(/\b#{Regexp.escape(name)}\b/).size } == 1

          calls = direct_calls(node, fixtures)
          found[name] = calls.join(" ") if calls && !calls.empty?
        end
      end
      return found if found.empty?

      # An assertion or a fixture reader can itself be a helper method on
      # the test. Check the names the app gives its defs and macros too.
      expected = TEST_CALLS.map(&:to_s) | fixtures | TEST_HOOKS
      return {} if definitions.any? do |definition|
        definition.names&.any? { |pattern| expected.any? { |name| pattern === name } }
      end

      # Setup and the memoized reader must still belong to Rails.
      texts.each_value do |text|
        return {} if reflective_write?(text, texts)
        # Another file may set the memo by a computed name, including
        # through a bound method, or change the reader by evaluating text.
        return {} if text.match?(/\b(?:instance_variable_set|remove_instance_variable|instance_eval|class_eval|module_eval|eval|instance_exec|class_exec|module_exec|define_method|alias_method)\b/)
        return {} if text.match?(/@(?:view|controller)\b|\b(?:setup_with_controller|_helpers|view_context|view_context_class|helper_class|include_helper_modules|_view|TestController)\b/)
        return {} if text.match?(/(?:\bdef\s+|:)view\b|["']view["']|\b(?:alias|undef)\s+view\b/)
        return {} if text.gsub(/<\s*ActionView::TestCase\b/, "").include?("ActionView::TestCase")
      end
      found
    end

    # A helper also runs on the test itself. It can spell both the
    # writer and the variable at run time, even on an implicit self.
    #: (String, Hash[String, String]) -> bool
    def self.reflective_write?(text, texts)
      # A method taken from a constant can be bound to the test later.
      return false unless text.match?(/send|method|bind|attr|view|controller|alias|to_proc|&/)

      tree = Trees.of(text).value
      lists = Redefined.attribute_lists(tree)

      Trees.nodes(tree).any? do |node|
        if node.is_a?(Prism::BlockArgumentNode)
          value = node.expression
          next false if !value || value.is_a?(Prism::SymbolNode)
          # A computed symbol can dispatch on the test. Only follow a
          # local that still holds the Proc the method received.
          next true unless value.is_a?(Prism::LocalVariableReadNode)

          owner = enclosing_def(tree, value)
          parameter = owner&.parameters&.block
          next !owner || !parameter.is_a?(Prism::BlockParameterNode) || parameter.name != value.name ||
            !unchanged?(owner, parameter, value.name)
        end
        # Attribute writers change the same memo without spelling an
        # instance variable. A name can also come through a splat or alias.
        if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
          next true if %w[view view= controller=].include?(node.unescaped)
        end
        if node.is_a?(Prism::SymbolNode) && node.closing != ":"
          next true if %w[send public_send __send__ method public_method singleton_method].include?(node.unescaped)
        end
        next false unless node.is_a?(Prism::CallNode)
        next true if %i[view= controller=].include?(node.name)
        if Redefined::ATTRIBUTES.include?(node.name)
          args = node.arguments&.arguments || []
          next args.any? do |arg|
            parts = arg.is_a?(Prism::SplatNode) ? lists[arg]&.elements : [arg]
            next true unless parts

            parts.any? do |part|
              case part
              when Prism::SymbolNode, Prism::StringNode then %w[view controller].include?(part.unescaped)
              else true
              end
            end
          end
        end
        next true if node.name == :to_proc
        next true if %i[binding instance_method public_instance_method bind_call unbind].include?(node.name)
        next true if node.name == :bind && node.receiver
        next false unless %i[send __send__ public_send method public_method singleton_method].include?(node.name)

        first = node.arguments&.arguments&.first
        if first.is_a?(Prism::SymbolNode)
          unsafe_selector?(first)
        else
          # Even one argument can obtain a bound writer for a later call.
          node.name != :public_send || !fixed_selector?(node, tree, texts)
        end
      end
    end
    private_class_method :reflective_write?

    #: (Prism::SymbolNode) -> bool
    def self.unsafe_selector?(symbol)
      name = symbol.unescaped.to_sym
      OPENS.include?(name) || Redefined::ATTRIBUTES.include?(name) ||
        %i[public_method singleton_method instance_method public_instance_method binding
           module_eval module_exec remove_instance_variable alias_method define_method].include?(name)
    end
    private_class_method :unsafe_selector?

    #: (Prism::Node, Prism::Node) -> Prism::DefNode?
    def self.enclosing_def(tree, call)
      enclosing = Trees.nodes(tree).grep(Prism::DefNode).select do |one|
        one.location.start_offset <= call.location.start_offset && one.location.end_offset >= call.location.end_offset
      end
      return unless enclosing.one?

      node = enclosing.first
      node if node.is_a?(Prism::DefNode)
    end
    private_class_method :enclosing_def

    #: (Prism::DefNode, Prism::Node, Symbol) -> bool
    def self.unchanged?(node, parameter, name)
      Trees.nodes(node).each do |part|
        next if part.equal?(parameter)
        case part
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode, Prism::BlockLocalVariableNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode,
             Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
             Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          return false if part.name == name
        end
      end
      true
    end
    private_class_method :unchanged?

    # Only a required parameter never reassigned, with a literal selector at every
    # call of the same arity. A symbol reference can call the def indirectly.
    #: (Prism::CallNode, Prism::Node, Hash[String, String]) -> bool
    def self.fixed_selector?(call, tree, texts)
      arg = call.arguments&.arguments&.first
      return false unless arg.is_a?(Prism::LocalVariableReadNode)
      return false unless call.receiver.is_a?(Prism::ConstantPathNode) || call.receiver.is_a?(Prism::CallNode)

      node = enclosing_def(tree, call) or return false
      params = node.parameters or return false
      return false unless params.compact_child_nodes.all? { _1.is_a?(Prism::RequiredParameterNode) }
      index = params.requireds.index { _1.slice == arg.name.to_s } or return false
      return false unless unchanged?(node, params.requireds.fetch(index), arg.name)

      # Another definition can pass different arguments through super.
      definitions = 0
      seen = false
      texts.each_value do |source|
        next unless source.include?(node.name.to_s) || source.include?("\\")
        Trees.nodes(Trees.of(source).value).each do |other|
          definitions += 1 if other.is_a?(Prism::DefNode) && other.name == node.name
          if other.is_a?(Prism::SymbolNode) || other.is_a?(Prism::StringNode)
            return false if other.unescaped == node.name.to_s
          end
          next unless other.is_a?(Prism::CallNode) && other.name == node.name

          args = other.arguments&.arguments || []
          return false if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
          next unless args.size == params.requireds.size

          selector = args[index]
          return false unless selector.is_a?(Prism::SymbolNode) && !unsafe_selector?(selector)
          seen = true
        end
      end
      seen && definitions == 1
    end
    private_class_method :fixed_selector?

    # @rbs test: Prism::ClassNode
    #: (Prism::ClassNode, Array[String]) -> Array[String]?
    def self.direct_calls(test, fixtures)
      reads = 0
      body = test.body
      return unless body.is_a?(Prism::StatementsNode)

      names = [] #: Array[String]
      # The whole body of each local def is checked below as well.
      local = body.body.filter_map { _1.name if _1.is_a?(Prism::DefNode) }
      body.body.each do |statement|
        case statement
        when Prism::DefNode
          return if statement.receiver || %i[initialize setup teardown before_setup after_setup].include?(statement.name)
        when Prism::CallNode
          return if statement.receiver || !%i[test private public protected].include?(statement.name)
        else
          return
        end
        nodes = [statement] #: Array[Prism::Node]
        until nodes.empty?
          node = nodes.pop or break
          nodes.concat(node.compact_child_nodes)
          return if node.is_a?(Prism::BlockArgumentNode) && !node.expression.is_a?(Prism::SymbolNode)
          return if node.is_a?(Prism::SelfNode)
          return if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
          next unless node.is_a?(Prism::CallNode)
          return unless node.receiver || local.include?(node.name) || TEST_CALLS.include?(node.name) || fixtures.include?(node.name.to_s)
          return if ADDS.include?(node.name)
          return if %i[define_method prepend alias_method public_method singleton_method instance_method binding].include?(node.name)
          return if OPENS.include?(node.name) && !(node.name == :send && view?(node.receiver))
          if %i[stubs expects stub].include?(node.name)
            target = node.arguments&.arguments&.first
            return unless node.receiver && target.is_a?(Prism::SymbolNode)
          end
          reads += 1 if node.name == :view
          next unless view?(node.receiver) && node.receiver&.slice == "view"

          if node.name == :send
            target = node.arguments&.arguments&.first
            return unless target.is_a?(Prism::SymbolNode) && target.unescaped.match?(/\A\w+[?!]?\z/)
            return if OPENS.include?(target.unescaped.to_sym) || ADDS.include?(target.unescaped.to_sym)

            names << ":#{target.unescaped}"
          else
            return if OPENS.include?(node.name)

            names << node.name.to_s
          end
        end
      end
      return unless names.size == reads

      names.uniq.sort
    end
    private_class_method :direct_calls

    # The first place that may give the view another method, as "path:line",
    # nil where no text does. Only the specs count: `helper Badges` in a
    # controller is in what the booted app shows.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.opened(texts)
      texts.sort.each do |path, text|
        if path.match?(%r{\A(?:spec|test)/})
          line = line(Trees.parse(text).value) if text.match?(/helper|view/i)
        elsif text.match?(CHOICES)
          line = chosen(Trees.parse(text).value, path.start_with?("config/environments/"))
        end
        return "#{path}:#{line}" if line
      end
      nil
    end

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.line(tree)
      nodes = [tree] #: Array[Prism::Node]
      called = [] #: Array[String]
      stubbed = [] #: Array[[String, Integer]]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::DefNode then return node.location.start_line if view?(node.receiver)
        when Prism::SingletonClassNode then return node.location.start_line if view?(node.expression)
        when Prism::ModuleNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantPathWriteNode
          return node.location.start_line if made(node) == APPLICATION
        when Prism::CallNode
          return node.location.start_line if adds?(node) || CHOOSES.include?(node.name) || (view?(node.receiver) && OPENS.include?(node.name))

          called << node.name.to_s if view?(node.receiver)
          stubbed.concat(names(node).map { [_1, node.location.start_line] }) if stub?(node)
        end
      end
      found = stubbed.find { |name, _| name.empty? || called.include?(name) }
      found&.last
    end
    private_class_method :line

    # The last name of the constant that a node makes.
    # @rbs node: Prism::ModuleNode | Prism::ConstantWriteNode | Prism::ConstantOrWriteNode | Prism::ConstantPathWriteNode
    #: (Prism::ModuleNode | Prism::ConstantWriteNode | Prism::ConstantOrWriteNode | Prism::ConstantPathWriteNode) -> Symbol?
    def self.made(node)
      case node
      when Prism::ModuleNode then node.name
      when Prism::ConstantPathWriteNode then node.target.name
      else node.name
      end
    end
    private_class_method :made

    # The line where a text of the app chooses the helpers of a class by a
    # value, which may be another one in the process of the tests. A call that
    # every run makes is in what the booted app shows. A body of a method runs
    # when something calls it, and what the app calls while it boots is in the
    # app too.
    # @rbs node: Prism::Node
    # @rbs held: bool
    #: (Prism::Node, bool) -> Integer?
    def self.chosen(node, held)
      return nil if node.is_a?(Prism::DefNode)

      if held && node.is_a?(Prism::CallNode) && (CHOOSES.include?(node.name) || adds?(node))
        return node.location.start_line
      end
      # `return unless Rails.env.test?` holds what stands after it.
      children = node.compact_child_nodes
      left = false #: bool
      children.each do |child|
        found = chosen(child, held || left || CONDITIONS.any? { node.is_a?(_1) })
        return found if found

        left ||= node.is_a?(Prism::StatementsNode) && leaves?(child)
      end
      nil
    end
    private_class_method :chosen

    # Whether a statement may end the text or the block it stands in.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.leaves?(node)
      return false if node.is_a?(Prism::DefNode)

      node.is_a?(Prism::ReturnNode) || node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { leaves?(_1) }
    end
    private_class_method :leaves?

    # Whether a node is a bare call that gives the view.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.view?(node)
      node.is_a?(Prism::CallNode) && VIEWS.include?(node.name) && node.receiver.nil? && node.arguments.nil? && node.block.nil?
    end
    private_class_method :view?

    # `helper Badges` in the body of a group, or on a class. The word alone is
    # the view, or a class's.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.adds?(node)
      ADDS.include?(node.name) && !(node.arguments.nil? && node.block.nil?)
    end
    private_class_method :adds?

    # `allow(helper).to receive(:viewer)`.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.stub?(node)
      on = node.receiver
      on.is_a?(Prism::CallNode) && STUBS.include?(on.name) && (on.arguments&.arguments || []).any? { view?(_1) } && node.arguments&.arguments&.any? { receives(_1).any? } == true
    end
    private_class_method :stub?

    # The calls of `receive` in what a stub takes, as
    # `receive(:viewer).and_return(user)`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::CallNode]
    def self.receives(node)
      return [] unless node.is_a?(Prism::CallNode)
      return receives(node.receiver) if node.receiver

      RECEIVES.include?(node.name) ? [node] : []
    end
    private_class_method :receives

    # The names a stub gives, "" for one that the text does not spell.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def self.names(node)
      (node.arguments&.arguments || []).flat_map { receives(_1) }.flat_map do |call|
        (call.arguments&.arguments || []).flat_map do |given|
          keys = given.is_a?(Prism::KeywordHashNode) || given.is_a?(Prism::HashNode) ? given.elements.map { _1.is_a?(Prism::AssocNode) ? _1.key : nil } : [given]
          keys.map { |key| (key && Outline.spelled(key)).to_s[/\A[^.]*/].to_s }
        end
      end
    end
    private_class_method :names
  end
end
