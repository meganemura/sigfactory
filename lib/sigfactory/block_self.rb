# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "handed_on"
require_relative "trees"

module Sigfactory
  # The blocks that run with the self around them, by what the checker says
  # the call reaches, so that an instance variable such a block writes is a
  # write on the object of the method that holds it. Any other block may run
  # with another self: whoever gets the block as an object can hand it to
  # instance_exec or define_method. Pure: a text and the calls the checker
  # found in, offsets of blocks out. It knows Prism and nothing of the
  # checker, Rails, or files.
  module BlockSelf
    # A call with a literal block that writes an instance variable: the line
    # the call starts on, its name, and where the block starts. One line may
    # hold two calls of a name, which the checker's line does not tell
    # apart, so such calls are left out.
    Site = Data.define(
      :line, #: Integer
      :name, #: String
      :offset #: Integer
    )

    # The methods of Ruby's own that call their block with `yield`, or keep
    # it and call it, and that give the block to no code as an object. The
    # ones that change self (instance_eval, define_method, Class.new) are
    # not here, nor are the ones that give the block back (proc, lambda,
    # Hash.new, whose default_proc is the block).
    LISTS = %w[each each_with_index each_with_object each_slice each_cons each_entry reverse_each map flat_map collect_concat filter_map
               select filter reject partition group_by sort_by min_by max_by sum count find detect find_index inject reduce any? all?
               none? one? to_h zip take_while drop_while].freeze #: Array[String]
    CORE = {
      "Array" => LISTS + %w[each_index map! select! filter! reject! keep_if delete_if index rindex uniq fill fetch delete cycle],
      "Hash" => LISTS + %w[each_pair each_key each_value transform_values transform_keys transform_values! transform_keys! select!
                           filter! reject! keep_if delete_if fetch delete merge update],
      "Enumerable" => LISTS,
      "Integer" => %w[times upto downto],
      "Kernel" => %w[tap then loop fork],
      "Thread::Mutex" => %w[synchronize],
      "Monitor" => %w[synchronize],
      "Thread" => %w[.new .start .fork]
    }.freeze #: Hash[String, Array[String]]

    # The calls in the body of a test class whose block Rails runs on the
    # test, as the signatures say (Signatures::TEST_BLOCKS).
    ON_TESTS = %w[setup teardown test].freeze #: Array[String]
    RUNS_ON_TEST = ON_TESTS.map { "::ActiveSupport::TestCase.#{_1}" }.freeze #: Array[String]

    # A write of an instance variable in such a block: the line of the
    # write, and the call with the line it starts on.
    TestWrite = Data.define(
      :line, #: Integer
      :call, #: Integer
      :name #: String
    )

    # The calls that run a block as the body of the class they are on.
    EVALUATES = /\A(?:class|module)_(?:eval|exec)\z/ #: Regexp

    # The writes of a text in the blocks of ON_TESTS written straight in the
    # body of a class. A def, a class, or a module in the block has another
    # self. The checker gives a write by its line, so a call is left out
    # where a line of its writes holds a write on another self too.
    # @rbs text: String
    #: (String) -> Array[TestWrite]
    def self.test_writes(text)
      return [] unless text.include?("@") && ON_TESTS.any? { text.include?(_1) }

      found = [] #: Array[TestWrite]
      others = Set.new #: Set[Integer]
      nodes = [[Trees.parse(text).value, nil, false]] #: Array[[Prism::Node, Prism::CallNode?, bool]]
      nodes.each do |node, call, body|
        case node
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
          line = node.location.start_line
          call ? found << TestWrite.new(line:, call: call.location.start_line, name: call.name.to_s) : others << line
        when Prism::DefNode, Prism::ModuleNode, Prism::SingletonClassNode
          node.compact_child_nodes.each { nodes << [_1, nil, false] }
          next
        when Prism::ClassNode
          written = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact #: Array[Prism::Node]
          written.each { nodes << [_1, nil, true] }
          next
        when Prism::CallNode
          block = node.block
          if body && node.receiver.nil? && ON_TESTS.include?(node.name.to_s) && block.is_a?(Prism::BlockNode)
            node.compact_child_nodes.each { nodes << [_1, (_1.equal?(block) ? node : nil), false] }
            next
          end
        end
        node.compact_child_nodes.each { nodes << [_1, call, false] }
      end
      mixed = found.select { others.include?(_1.line) }.to_set { [_1.call, _1.name] }
      found.reject { mixed.include?([_1.call, _1.name]) }
    end

    # What a test hands to an assertion of Minitest is as it was.
    ASSERTS = /\A(?:assert|refute)(?:_not)?(?:_equal|_empty|_includes|_nil|_same|_kind_of|_instance_of|_predicate|_operator)?\z/ #: Regexp

    # The variables that such a block of the texts reads where the value may
    # change there, or may go to code that changes it: `setup { @rows << 1 }`.
    # @rbs texts: Enumerable[String]
    #: (Enumerable[String]) -> Set[String]
    def self.changed(texts)
      way = HandedOn.new { |call| call.receiver.nil? && ASSERTS.match?(call.name) }
      found = Set.new #: Set[String]
      texts.each do |text|
        next unless text.include?("@") && ON_TESTS.any? { text.include?(_1) }

        blocks = [Trees.parse(text).value] #: Array[Prism::Node]
        blocks.each do |node|
          blocks.concat(node.compact_child_nodes)
          block = node.block if node.is_a?(Prism::CallNode) && ON_TESTS.include?(node.name.to_s)
          body = block.body if block.is_a?(Prism::BlockNode)
          next unless body

          paths = [[body]] #: Array[Array[Prism::Node]]
          paths.each do |path|
            part = path.fetch(-1)
            part.compact_child_nodes.each { paths << [*path, _1] }
            found << part.name.to_s if part.is_a?(Prism::InstanceVariableReadNode) && way.way(path)
          end
        end
      end
      found
    end

    # The variables that the texts write in the body of a library's class or
    # module, each with the class and the first place: test_helper.rb may open
    # ActiveSupport::TestCase again, whose `setup` runs on every test. A body
    # is the block of `class_eval` on the name too.
    # @rbs texts: Hash[String, String]
    # @rbs library: ^(String) -> bool
    #: (Hash[String, String], ^(String) -> bool) -> Hash[[String, String], String]
    def self.library_writes(texts, library)
      found = {} #: Hash[[String, String], String]
      texts.each do |path, text|
        next unless text.b.include?("@")

        nodes = [[Trees.parse(text).value, nil]] #: Array[[Prism::Node, String?]]
        nodes.each do |node, around|
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = node.constant_path.slice
            # Ruby makes a class named alone where the statement stands, and
            # looks the start of a path up in what stands around it.
            around = (named(name, around, library) if name.include?("::")) || [around, name.delete_prefix("::")].compact.join("::")
          when Prism::CallNode
            receiver = node.receiver
            on = named(receiver.slice, around, library) if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
            if on && EVALUATES.match?(node.name) && node.block.is_a?(Prism::BlockNode)
              nodes << [node.block, on]
              next
            end
          when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
            found[["::#{around}", node.name.to_s]] ||= "#{path}:#{node.location.start_line}" if around && library.call(around)
          end
          node.compact_child_nodes.each { nodes << [_1, around] }
        end
      end
      found
    end

    # The library's class or module that a constant written there names, from
    # the nearest name around it out, or nil.
    # @rbs written: String
    # @rbs around: String?
    # @rbs library: ^(String) -> bool
    #: (String, String?, ^(String) -> bool) -> String?
    def self.named(written, around, library)
      return library.call(written.delete_prefix("::")) ? written.delete_prefix("::") : nil if written.start_with?("::")

      spaces = around.to_s.split("::")
      spaces.size.downto(0).map { [*spaces.first(_1), written].join("::") }.find { library.call(_1) }
    end
    private_class_method :named

    # Whether each call that the checker found at such a place reached the
    # method of Rails' test class.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> bool
    def self.on_test?(calls)
      !calls.empty? && calls.all? { |call| call.kind == "typed" && !call.reached.empty? && (call.reached - RUNS_ON_TEST).empty? }
    end

    # The calls of a text whose literal block writes an instance variable.
    # @rbs text: String
    #: (String) -> Array[Site]
    def self.sites(text)
      return [] unless text.include?("@")

      found = [] #: Array[Site]
      lines = Hash.new(0) #: Hash[[Integer, String], Integer]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        line = node.location.start_line
        lines[[line, node.name.to_s]] += 1
        block = node.block
        next unless block.is_a?(Prism::BlockNode) && !Outline.ivar_writes(block, bodies: false).empty?

        found << Site.new(line:, name: node.name.to_s, offset: block.location.start_offset)
      end
      found.select { lines[[_1.line, _1.name]] == 1 }
    end

    # Calls that may hand a method's own block on, or run a string that does.
    HANDS = (Outline::OTHER_SELF + %i[binding eval method public_method instance_method send __send__ public_send]).freeze #: Array[Symbol]

    # The methods of the texts that do no more with their block than `yield`
    # to it, as "Owner#name" or "Owner.name" with no leading colons. A yield
    # keeps the self that the block was written with. The def takes no block
    # parameter, forwards nothing with `...` or `super`, and runs nothing
    # that may, and it is the one definition of its name in the texts, so no
    # subclass, module, or object answers the name with another body.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> Set[String]
    def self.yielders(texts, definitions)
      found = Set.new #: Set[String]
      return found if definitions.any? { _1.names.nil? && !_1.label.start_with?("prepend", "load of a computed path") }

      texts.each do |path, text|
        next unless text.include?("yield")

        nodes = [Trees.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::DefNode) && yields_alone?(node)

          named = definitions.select { ClosedWorld.gives?(_1, node.name.to_s) }
          one = named.first
          next unless named.size == 1 && one && one.path == path && one.offset == node.location.start_offset

          (one.owners || []).each { found << "#{_1.delete_prefix("::")}#{one.singleton ? "." : "#"}#{node.name}" }
        end
      end
      found
    end

    # @rbs definition: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.yields_alone?(definition)
      parameters = definition.parameters
      return false if parameters && (parameters.block || parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode))

      yields = false
      nodes = [definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        return false if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
        return false if node.is_a?(Prism::CallNode) && HANDS.include?(node.name)

        yields ||= node.is_a?(Prism::YieldNode)
        nodes.concat(node.compact_child_nodes)
      end
      yields
    end

    # The places of the sites whose every call reaches a method of CORE or
    # one of yielding (yielders), by
    # path. held says of a class of Ruby's own and a name whether code
    # outside Ruby may give the name another body there, and doubted holds
    # the lines where a definition of the app may answer in its place.
    # @rbs sites: Hash[String, Array[Site]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs held: Set[String]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs yielding: Set[String]
    # @rbs tests: Set[[String, Integer, String]] -- the places of the calls of test_writes
    #: (Hash[String, Array[Site]], Array[Parameters::Call], Set[String], Set[[String, Integer]], ?yielding: Set[String], ?tests: Set[[String, Integer, String]]) -> Hash[String, Set[Integer]]
    def self.kept(sites, calls, held, doubted, yielding: Set.new, tests: Set.new)
      wanted = sites.flat_map { |path, found| found.map { [path, _1.line, _1.name] } }.to_set #: Set[[String, Integer, String]]
      seen = calls.select { wanted.include?([_1.path, _1.line, _1.name]) }.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      found = {} #: Hash[String, Set[Integer]]
      sites.each do |path, each|
        each.each do |site|
          reaching = seen.fetch([path, site.line, site.name], []) #: Array[Parameters::Call]
          next if reaching.empty? || doubted.include?([path, site.line])
          next unless (tests.include?([path, site.line, site.name]) && on_test?(reaching)) || reaching.all? { |call| call.kind == "typed" && !call.reached.empty? && call.reached.all? { core?(_1, held) || yielding.include?(_1.delete_prefix("::")) } }

          (found[path] ||= Set.new) << site.offset
        end
      end
      found
    end

    # @rbs method: String
    # @rbs held: Set[String]
    #: (String, Set[String]) -> bool
    def self.core?(method, held)
      match = method.match(/\A::(?<owner>[\w:]+)(?<side>[#.])(?<name>.+)\z/) or return false
      name = match[:side] == "." ? ".#{match[:name]}" : match[:name].to_s

      CORE.fetch(match[:owner].to_s, []).include?(name) && !held.include?("#{match[:owner]}#{match[:side]}#{match[:name]}") && !held.include?(match[:owner].to_s)
    end
  end
end
