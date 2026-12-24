# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../outline"
require_relative "../redefined"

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
    # view of the group.
    ADDS = %i[helper helper_method helper_attr include_helper_modules! helper_class].freeze #: Array[Symbol]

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
        next unless path.match?(%r{\A(?:spec|test)/}) && text.match?(/\b(?:helper|_?view)/)

        line = line(Prism.parse(text).value)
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
        when Prism::CallNode
          return node.location.start_line if adds?(node) || (view?(node.receiver) && OPENS.include?(node.name))

          called << node.name.to_s if view?(node.receiver)
          stubbed.concat(names(node).map { [_1, node.location.start_line] }) if stub?(node)
        end
      end
      found = stubbed.find { |name, _| name.empty? || called.include?(name) }
      found&.last
    end
    private_class_method :line

    # Whether a node is a bare call that gives the view.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.view?(node)
      node.is_a?(Prism::CallNode) && VIEWS.include?(node.name) && node.receiver.nil? && node.arguments.nil? && node.block.nil?
    end
    private_class_method :view?

    # `helper Badges` in the body of a group. The word alone is the view.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.adds?(node)
      (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && ADDS.include?(node.name) && !(node.arguments.nil? && node.block.nil?)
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
