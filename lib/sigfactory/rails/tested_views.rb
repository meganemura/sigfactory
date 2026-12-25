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
