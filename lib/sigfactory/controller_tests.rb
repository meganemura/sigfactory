# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "facts"
require_relative "outline"
require_relative "raises"
require_relative "trees"

module Sigfactory
  # Which tests below ActionController::TestCase answer the app's route
  # helpers, and which helpers. Rails answers `order_path(3)` there in a
  # method_missing, which sends the name to the test's controller while the
  # test has one and the test's routes give the name.
  #
  # What the call gives is a String wherever no other method has the name of
  # the helper, so that is asked for each name, of the booted app
  # (Facts#route_overrides) and of every text. Whether the call gets that
  # far (the controller is made, the routes are the app's, the call comes
  # after Rails' own setup) decides only whether a call that raises is still
  # reported, so one place in the tests that may change any of it takes the
  # helpers away from all of them.
  #
  # Pure: texts and what the facts hold in, answers out. It knows Prism and
  # nothing of Steep, RBS, or files.
  module ControllerTests
    TEST_CASE = "ActionController::TestCase" #: String
    # The classes above such a test, but for Ruby's own.
    ABOVE = %w[ActionController::TestCase ActiveSupport::TestCase Minitest::Test Minitest::Runnable].freeze #: Array[String]
    # The keys, among what the app's files write, of the first place in the
    # tests that may change what a controller test answers with, and of each
    # helper's name that a text spells.
    MOVED = "controller tests moved" #: String
    SPELLED = "controller test route " #: String
    # The key of each class with a method of a helper's name whose own name a
    # text spells as a symbol or a string.
    NAMED = "controller test class named " #: String
    # The keys that hold what the texts say of the lines of classes
    # (Raises::Lines), where a class of the app has a def of such a name.
    OPEN = "controller test lines open" #: String
    LOOSE = "controller test lines loose " #: String
    PARENTS = "controller test lines above " #: String
    # What stands around a def that its class or module itself gets.
    BODIES = [Prism::ProgramNode, Prism::StatementsNode, Prism::ClassNode, Prism::ModuleNode].freeze #: Array[singleton(Prism::Node)]
    # Only these folders hold a test, or what only a test mixes in.
    FOLDERS = %w[test/ spec/].freeze #: Array[String]
    # Rails' own methods on the way, as a call, a def, a symbol, or a string.
    NAMES = %w[
      controller_class controller_class= _controller_class _controller_class= determine_default_controller_class determine_constant_from_test_name
      setup_controller_request_and_response before_setup with_routing skip_callback reset_callbacks set_callback disable_clear_and_finalize=
      @controller @routes
    ].to_set.freeze #: Set[String]
    # Writers with a name that much else has, which count as a def or a call.
    WRITERS = %i[controller= routes=].freeze #: Array[Symbol]
    ACCESSORS = %i[attr_writer attr_accessor].freeze #: Array[Symbol]
    # What changes the routes, on what a method called routes gives.
    DRAWS = %i[draw clear! append prepend].freeze #: Array[Symbol]
    WORDS = /controller_class|determine_|setup_controller|before_setup|with_routing|_callback|@controller|@routes|clear_and_finalize|\btests\b|prepend|routes|attr_|(?:controller|routes)\s*=/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.moved(texts)
      texts.sort.each do |path, text|
        next unless path.start_with?(*FOLDERS) && text.match?(WORDS)

        nodes = [[Trees.parse(text).value, false]] #: Array[[Prism::Node, bool]]
        nodes.each do |node, in_class|
          return "#{path}:#{node.location.start_line}" if moves?(node, in_class)

          # The statements of a class body itself, where `tests` names the
          # controller of that class alone (Outline::Namespace#tests).
          body = node.is_a?(Prism::ClassNode) || (in_class && node.is_a?(Prism::StatementsNode))
          node.compact_child_nodes.each { nodes << [_1, body] }
        end
      end
      nil
    end

    # @rbs node: Prism::Node
    # @rbs in_class: bool
    #: (Prism::Node, bool) -> bool
    def self.moves?(node, in_class)
      case node
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
           Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        NAMES.include?(node.name.to_s)
      when Prism::SymbolNode, Prism::StringNode
        NAMES.include?(node.unescaped)
      when Prism::DefNode
        NAMES.include?(node.name.to_s) || WRITERS.include?(node.name) || node.name == :tests
      when Prism::CallNode
        called?(node, in_class)
      else
        false
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs in_class: bool
    #: (Prism::CallNode, bool) -> bool
    def self.called?(node, in_class)
      name = node.name
      given = node.arguments&.arguments || []
      receiver = node.receiver
      return true if NAMES.include?(name.to_s) || WRITERS.include?(name)
      return !in_class || !receiver.nil? if name == :tests && !given.empty?
      return given.any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && WRITERS.include?(:"#{_1.unescaped}=") } if ACCESSORS.include?(name)
      return given.any? { |one| one.is_a?(Prism::KeywordHashNode) && one.slice.match?(/prepend|\*\*/) } if name == :setup

      DRAWS.include?(name) && receiver.is_a?(Prism::CallNode) && receiver.name == :routes
    end

    # The first place that spells the last name of each class as a symbol or
    # a string, which may give the constant another class before a file that
    # opens the class runs again. The call that writes it may have a computed
    # name of its own: `Object.send(verb, :Reader, OrdersController)`.
    # @rbs texts: Hash[String, String]
    # @rbs classes: Array[String]
    #: (Hash[String, String], Array[String]) -> Hash[String, String]
    def self.named(texts, classes)
      found = {} #: Hash[String, String]
      return found if classes.empty?

      texts.sort.each do |path, text|
        next unless classes.any? { text.include?(_1) }

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
            last = node.unescaped.split("::").last.to_s
            found[last] ||= "#{path}:#{node.location.start_line}" if classes.include?(last)
          end
          nodes.concat(node.compact_child_nodes)
        end
      end
      found
    end

    # The first text that spells the name of each helper, as a symbol or a
    # string, also one with a part that is computed, or that names a module
    # of a library which has a method of that name (Facts#route_overrides).
    # Such a text may hand the method to a test or to a controller. What a
    # def gives, and to whom, is Redefined's to say (Writer#tested_routes).
    # @rbs texts: Hash[String, String]
    # @rbs helpers: Array[String]
    # @rbs held: Hash[String, Array[String]]
    #: (Hash[String, String], Array[String], ?Hash[String, Array[String]]) -> Hash[String, String]
    def self.spelled(texts, helpers, held = {})
      found = {} #: Hash[String, String]
      return found if helpers.empty?

      named = held.transform_values { |modules| modules.map { _1.split("::").last.to_s } }
      texts.sort.each do |path, text|
        named.each { |helper, modules| found[helper] ||= path if modules.any? { _1.empty? || text.match?(/\b#{Regexp.escape(_1)}\b/) } }
        next unless text.match?(/_path|_url|\#\{/)

        Outline.spelled_names(Trees.parse(text).value, helpers).each { found[_1] ||= path }
      end
      found
    end

    # The first text with a def of each helper's name that stands anywhere
    # but in the body of a class or module itself. Whoever runs a block, as
    # in `proc { def order_path = 1 }`, says which class gets the method.
    # @rbs texts: Hash[String, String]
    # @rbs helpers: Array[String]
    #: (Hash[String, String], Array[String]) -> Hash[String, String]
    def self.loose_defs(texts, helpers)
      found = {} #: Hash[String, String]
      texts.sort.each do |path, text|
        next unless text.match?(/_path|_url/)

        nodes = [[Trees.parse(text).value, true]] #: Array[[Prism::Node, bool]]
        nodes.each do |node, plain|
          found[node.name.to_s] ||= path if node.is_a?(Prism::DefNode) && !plain && helpers.include?(node.name.to_s)
          body = plain && (BODIES.include?(node.class) || (node.is_a?(Prism::SingletonClassNode) && node.expression.is_a?(Prism::SelfNode)))
          node.compact_child_nodes.each { nodes << [_1, body] }
        end
      end
      found
    end

    # What the texts say of the lines of classes, as keys and back.
    # @rbs lines: Raises::Lines
    #: (Raises::Lines) -> Hash[String, String]
    def self.keys(lines)
      found = lines.loose.to_h { ["#{LOOSE}#{_1}", ""] }
      lines.parents.each { |name, above| found["#{PARENTS}#{name}"] = above.to_a.join(" ") }
      lines.open ? found.merge(OPEN => "") : found
    end

    # @rbs written: Hash[String, String]
    #: (Hash[String, String]) -> Raises::Lines
    def self.lines(written)
      Raises::Lines.new(
        open: written.key?(OPEN),
        loose: written.keys.filter_map { _1.delete_prefix(LOOSE) if _1.start_with?(LOOSE) }.to_set,
        parents: written.filter_map { |key, above| [key.delete_prefix(PARENTS), above.empty? ? Set[""] : above.split(" ", -1).to_set] if key.start_with?(PARENTS) }.to_h
      )
    end

    # The controller a test is of, or why it is none that is known: the one
    # constant `tests` names, else the class of the test's own name without
    # its last "Test".
    # @rbs name: String
    # @rbs written: Array[Outline::Reference | false]
    # @rbs resolve: ^(Outline::Reference) -> String?
    #: (String, Array[Outline::Reference | false], ^(Outline::Reference) -> String?) -> String?
    def self.controller(name, written, resolve)
      return name.end_with?("Test") ? name.delete_suffix("Test") : nil if written.empty?

      only = written.first
      resolve.call(only) if written.one? && only
    end
  end
end
