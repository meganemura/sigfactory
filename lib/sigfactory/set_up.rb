# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "assigned"
require_relative "diagnosis"
require_relative "reader_tests"
require_relative "specs"
require_relative "trees"

module Sigfactory
  # Finds the refusals of a nil that a test cannot read, since the instance
  # variable was written before, as the class's `setup` does for each test:
  #
  #     class OrderTest < ActiveSupport::TestCase
  #       def setup
  #         @order = Order.new
  #       end
  #
  #       test("a total") { @order.total }
  #     end
  #
  # The checker does not know that `setup` runs first, so it takes nil among
  # what `@order` gives.
  #
  # `written` gives the text with a local of the same length in place of each
  # such read, `_order`, which the opening line of the test sets to the
  # variable without nil. No read moves. The checker then says what is left
  # of its refusals, so a method that an Order lacks stays refused.
  #
  # `setup` counts where it is a def in the body of the class or a call there
  # with a block, and writes the variable in a statement of its own that
  # nothing before it can skip. Rails runs the blocks one after another and
  # passes over the rest where one throws `:abort`, so the caller says whether
  # a text of the tests may do that. A read counts in
  # a `test` block or a `test_` def of that body, and in a block there only of a
  # call that is known to run it on the test. The caller names the variables
  # that no write gives nil.
  #
  # So a variable that holds a value once holds one from then on. A read counts
  # too behind a write in the same body (`@dir = Dir.mktmpdir` and then
  # `File.join(@dir, "a")` in `setup` itself), and where a test of the variable
  # leads to it (`Process.kill("TERM", @child) if @child`).
  #
  # A method of the class that only its tests call, as `build_order` is, runs
  # after `setup` too. It counts by its name: any place of the file outside
  # them that spells the name may be a call that comes first. One that a
  # `setup` calls has the variables written before that call.
  #
  # `teardown` reads what `setup` wrote. It also runs after a `setup` that
  # raised, with the variable still nil: that test has failed by then, and says
  # so, so a finding there would ask for nothing more.
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class SetUp
    # Prose such as "receive email" cannot replace a helper. Ignore only
    # HTML views with no code except simple single-quoted output. Any
    # other tag can run arbitrary Ruby, including an indirect replacement.
    #: (Hash[String, String]) -> Array[String]
    def self.helper_sources(texts)
      # ERB can be evaluated on a different receiver outside the view.
      # Keep all sources together when a caller selects the binding.
      return texts.values if texts.any? { |_, text| text.match?(/\b(?:ERB|binding|Object|BasicObject|Kernel|ObjectSpace|ExampleGroup|TracePoint|to_proc|current_example|example_groups?|each_object)\b/) }
      # A replacement sent indirectly in application code may run before
      # a let is read. The direct mock matcher cannot resolve these calls.
      return texts.values if texts.any? do |_, text|
        text.match?(/\b(?:send|__send__|public_send|define_method|define_singleton_method|eval|class_exec|module_eval|module_exec|instance_eval|instance_exec)\b/)
      end

      # Example order can be randomized. Even an example in another
      # file can change this group by reaching it through RSpec.world.
      example_seen = false
      texts.each do |path, text|
        if path.start_with?("spec/")
          return texts.values unless plain_examples?(text)
          if text.match?(/\bit\b/)
            return texts.values if example_seen
            example_seen = true
          end
        end
        return texts.values if !path.start_with?("spec/") && text.match?(/\b(?:RSpec|let|shared_context|shared_examples)\b/)
        next unless text.match?(/\b(?:class_eval|alias_method|method|public_method|singleton_method|instance_method|public_instance_method|extend|include|prepend)\b/)

        tree = Trees.of(text)
        return texts.values unless tree.success?
        Trees.nodes(tree.value).each do |node|
          if (node.is_a?(Prism::DefNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::SingletonClassNode)) && node.slice.match?(/\b(?:extend|include|prepend)\b/)
            return texts.values
          end
          next unless node.is_a?(Prism::CallNode)
          if %i[extend prepend include].include?(node.name) && (target = node.receiver)
            target = target.receiver if target.is_a?(Prism::CallNode) && target.name == :singleton_class
            return texts.values unless target.is_a?(Prism::ConstantReadNode) || target.is_a?(Prism::ConstantPathNode)
          end
          return texts.values if node.name == :extend && path.start_with?("spec/", "test/")
          return texts.values if %i[method public_method singleton_method instance_method public_instance_method].include?(node.name)

          if node.name == :alias_method
            target = node.arguments&.arguments&.first
            return texts.values unless target.is_a?(Prism::SymbolNode) && target.unescaped.end_with?("?", "!", "=")
          end
          next unless node.name == :class_eval
          block = node.block
          return texts.values if node.arguments || !block.is_a?(Prism::BlockNode) || block.parameters
          body = block.body
          return texts.values unless body.is_a?(Prism::StatementsNode) && body.body.all? { _1.is_a?(Prism::DefNode) && !_1.receiver }
        end
      end

      texts.map do |path, text|
        next text unless path.start_with?("app/views/") || path.end_with?(".erb")
        return texts.values unless path.start_with?("app/views/") && path.end_with?(".html.erb")

        prose = text.gsub(/<%=[ \t]*'[^'\\%<\r\n]*'[ \t]*%>/, "")
        # A caller may strip or dedent a percent line before rendering.
        return texts.values if prose.include?("%")
        # Kernel.load can read a view as Ruby regardless of its suffix.
        return texts.values if Trees.of(text).success?

        ""
      end
    end

    # A hook can be registered under an application-specific name. Only
    # descend through groups whose declarations cannot run such a hook.
    #: (String, ?String?) -> bool
    def self.plain_examples?(text, name = nil)
      tree = Trees.of(text)
      return false unless tree.success?

      argument = nil #: String?
      literals = Specs.literal_lets(text)
      pending = [] #: Array[[Prism::Node, Array[String]]]
      tree.value.statements.body.each { pending << [_1, []] }
      until pending.empty?
        call, local = pending.pop || break
        return false unless call.is_a?(Prism::CallNode)
        args = call.arguments&.arguments || []
        if call.name == :require && !call.receiver && !call.block
          file = args.first
          return false unless args.one? && file.is_a?(Prism::StringNode) && %w[rails_helper spec_helper rspec/rails rspec/mocks].include?(file.unescaped)
          next
        end

        block = call.block
        return false unless block.is_a?(Prism::BlockNode) && !block.parameters
        if Specs.group?(call)
          return false unless args.one? && (args.first.is_a?(Prism::ConstantReadNode) || args.first.is_a?(Prism::StringNode))
          body = block.body
          return false unless body.is_a?(Prism::StatementsNode)
          # An earlier example could pass dup or clone to application
          # code and thereby give away the group. Every argument must
          # be a literal let of this exact group, never a bare method.
          helpers = body.body.filter_map do |statement|
            next unless statement.is_a?(Prism::CallNode) && statement.name == :let
            key = statement.arguments&.arguments&.first
            key.unescaped if key.is_a?(Prism::SymbolNode)
          end
          body.body.each { pending << [_1, helpers] }
        elsif !call.receiver && call.name == :it
          return false unless args.empty? || (args.one? && args.first.is_a?(Prism::StringNode))
          body = block.body
          return false unless body.is_a?(Prism::StatementsNode) && body.body.one?
          send = body.body.first
          return false unless send.is_a?(Prism::CallNode) && send.receiver.is_a?(Prism::ConstantReadNode) && !send.block
          values = send.arguments&.arguments
          return false unless values&.one?
          read = values.first
          return false unless read.is_a?(Prism::CallNode) && !read.receiver && !read.arguments && !read.block
          return false unless local.include?(read.name.to_s)
          return false if argument
          argument = read.name.to_s
        elsif !call.receiver && call.name == :let
          return false unless literals.key?(call.location.start_line) && block.body.is_a?(Prism::StatementsNode)
          value = block.body.body
          return false unless value.one? && (value.first.is_a?(Prism::NilNode) || value.first.is_a?(Prism::SymbolNode))
          return false unless args.one? && args.first.is_a?(Prism::SymbolNode)
        else
          return false
        end
      end
      name.nil? || name == argument
    end

    # Code run outside the example can install a method on the example
    # itself or on a module it extends. Check the name before removing
    # the fallback that a non-Ruby template would otherwise provide.
    #: (Hash[String, String]) -> Set[Symbol]
    def self.helper_definitions(texts)
      found = Set.new #: Set[Symbol]
      texts.each do |path, text|
        next unless path.end_with?(".rb", ".rake", ".ru")

        tree = Trees.of(text)
        return Set[Assigned::Code::UNKNOWN] unless tree.success?
        found.merge(Assigned::Code.defined_names(tree.value))
      end
      found
    end

    # A setup in a different file may replace the helper or its
    # constructor before the example runs. A dynamic stub can name
    # either. Treat receive as a matcher only with RSpec in use.
    #: (Array[String], String, String, rspec: bool, ?constructor: bool) -> bool
    def self.helper_stubbed?(texts, name, target, rspec:, constructor: true)
      held = constructor ? [name, "new", "allocate"] : [name]
      texts.any? do |text|
        matcher = rspec && text.match?(/\b(?:receive|receive_messages|receive_message_chain|should_receive)\b/)
        next false unless matcher || text.match?(/\b(?:stub|stubs|expects|stub_const|define_singleton_method)\b/)

        tree = Trees.of(text)
        !tree.success? || Trees.nodes(tree.value).any? do |node|
          next false unless node.is_a?(Prism::CallNode)
          message = rspec && %i[receive receive_messages receive_message_chain should_receive].include?(node.name)
          next false unless message || %i[stub stubs expects stub_const define_singleton_method].include?(node.name)

          args = node.arguments&.arguments
          label = args&.first
          if node.name == :receive_messages
            next true unless label.is_a?(Prism::KeywordHashNode) || label.is_a?(Prism::HashNode)

            next label.elements.any? do |pair|
              next true unless pair.is_a?(Prism::AssocNode)
              key = pair.key
              next true unless key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)

              held.include?(key.unescaped)
            end
          end
          if node.name == :receive_message_chain && label.is_a?(Prism::StringNode)
            next held.include?(label.unescaped.split(".").first.to_s)
          end
          if node.name == :stub_const
            if label.is_a?(Prism::ConstantReadNode) || label.is_a?(Prism::ConstantPathNode)
              label = args&.at(1)
            end
            next true unless label.is_a?(Prism::SymbolNode) || label.is_a?(Prism::StringNode)

            next target.split("::").include?(label.unescaped) || target == label.unescaped
          end
          next true unless label.is_a?(Prism::SymbolNode) || label.is_a?(Prism::StringNode)

          held.include?(label.unescaped)
        end
      end
    end

    # A new inherited from an application superclass may be a factory
    # returning an unrelated object. Do not rely on a synthesized .new
    # declaration when that lookup has changed.
    #: (Facts, String) -> bool
    def self.ordinary_new?(facts, target)
      seen = Set.new #: Set[String]
      while (klass = facts.namespace(target))
        return false unless seen.add?(target) && klass.kind == "class" && klass.extends.empty?
        return false if klass.defined_methods.any? { _1.singleton && %w[new allocate].include?(_1.name) }

        above = klass.superclass or return true
        target = above.delete_prefix("::")
      end
      !seen.empty? && %w[Object BasicObject ActiveRecord::Base].include?(target)
    end

    # A top-level test can have the same last name as a test nested
    # under a constant. A reference elsewhere, including one in a
    # module body, could reopen the test or make a subclass.
    #: (Array[String], String) -> bool
    def self.single_helper_owner?(texts, owner)
      name = owner.split("::").last.to_s
      pattern = /\b#{Regexp.escape(name)}\b/
      count = 0
      texts.each do |text|
        next unless text.match?(pattern)

        tree = Trees.of(text)
        return false unless tree.success?

        definitions = tree.value.statements.body.count do |node|
          next false unless node.is_a?(Prism::ClassNode)
          if node.constant_path.slice == owner
            count += 1
            next true
          end
          owner != name && node.constant_path.slice == name
        end
        return false unless definitions == text.scan(pattern).size
      end
      count == 1
    end

    # A helper with one constructor expression can use the result already
    # checked at that call. Never guess a class from the helper's name.
    #: (String) -> Array[[String, String, Prism::CallNode]]
    def self.helper_values(text)
      tree = Trees.of(text)
      return [] unless tree.success?

      found = [] #: Array[[String, String, Prism::CallNode]]
      tree.value.statements.body.each do |klass|
        next unless klass.is_a?(Prism::ClassNode) && klass.superclass&.slice == "ActiveSupport::TestCase"
        owner = klass.constant_path.slice
        next unless owner.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*Test\z/)
        next if Trees.nodes(klass).any? do |part|
          case part
          when Prism::AliasMethodNode, Prism::UndefNode then true
          when Prism::CallNode
            next false if %i[attr attr_reader attr_writer attr_accessor].include?(part.name)

            Redefined::NAMED_DEFINERS.include?(part.name) || %i[class_eval instance_eval prepend extend].include?(part.name)
          else false
          end
        end

        body = klass.body
        next unless body.is_a?(Prism::StatementsNode)

        # An attribute reader can replace a def without another def
        # appearing in the class. A computed name could replace any helper.
        definitions = Assigned::Code.defined_names(klass).tally
        next if definitions.key?(Assigned::Code::UNKNOWN)

        body.body.each do |method|
          next unless method.is_a?(Prism::DefNode) && !method.receiver && method.name.to_s.match?(/\A[a-z_]\w*\z/)
          next if method.name.to_s.start_with?("test_") || %i[setup teardown initialize].include?(method.name)

          statements = method.body
          next unless statements.is_a?(Prism::StatementsNode) && statements.body.one?

          call = statements.body.first
          next unless call.is_a?(Prism::CallNode) && call.name == :new && !call.block && !call.safe_navigation?
          next unless call.receiver&.slice&.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
          next if Trees.nodes(method).any? { _1.is_a?(Prism::ReturnNode) || _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::YieldNode) }
          next if Trees.nodes(klass).any? do |part|
            next false unless part.is_a?(Prism::CallNode) && %i[stub stubs expects receive].include?(part.name)

            label = part.arguments&.arguments&.first
            !label.is_a?(Prism::SymbolNode) || [method.name.to_s, "new", "allocate"].include?(label.unescaped)
          end

          next unless definitions[method.name] == 1

          found << [owner, method.name.to_s, call]
        end
      end
      found
    end

    # The test's own calls that run their block on the test itself, and a
    # lambda that they are given (`assert_difference -> { @order.total }`).
    KEEPS = %i[
      assert_changes assert_difference assert_emails assert_enqueued_emails assert_enqueued_jobs assert_enqueued_with assert_no_changes
      assert_no_difference assert_no_emails assert_no_enqueued_emails assert_no_enqueued_jobs assert_no_performed_jobs assert_no_queries
      assert_nothing_raised assert_output assert_performed_jobs assert_performed_with assert_queries_count assert_raise assert_raises
      assert_silent capture_io freeze_time perform_enqueued_jobs travel travel_to
    ].to_set.freeze #: Set[Symbol]

    # What Minitest adds to every object, whose block it only yields to:
    # `Time.stub(:now, noon) { @order.total }`. A constant's alone counts.
    STUB = :stub #: Symbol

    # The calls whose block runs on the object that wrote it: Ruby's own
    # threads and iterators, and two of Rails. The names count on any
    # receiver, so the caller says whether a text of the app may define one
    # of them that runs the block on another object (`yields?`).
    THREADS = %i[new start fork].freeze #: Array[Symbol]
    YIELDS = %i[
      all? any? count each each_pair each_slice each_with_index each_with_object filter_map find flat_map map none? reject select subscribed sum
      tap then times transaction upto with_connection
    ].to_set.freeze #: Set[Symbol]

    # A call of a method by a name that the text may not give.
    SENDS = /\b(?:public_send|send|__send__|method|public_method)\b/ #: Regexp

    # The library's classes whose `setup` runs before each test.
    CASES = %w[
      ActiveSupport::TestCase ActiveJob::TestCase ActionCable::TestCase ActionCable::Channel::TestCase ActionCable::Connection::TestCase
      ActionController::TestCase ActionDispatch::IntegrationTest ActionDispatch::SystemTestCase ActionMailbox::TestCase ActionMailer::TestCase
      ActionView::TestCase Rails::Generators::TestCase
    ].freeze #: Array[String]

    # What a text may do so that `setup` does not run first, or that the
    # variable is gone: a `test` or a `setup` of its own, a callback skipped.
    UNSETTLED = /\bremove_instance_variable\b|\bskip_callback\b|\bdef (?:self\.)?test\b|\bdef self\.setup\b|\b(?:define_\w*method|alias\w*|undef\w*|remove_method)\b.*\b(?:test|setup)\b(?!_)/ #: Regexp

    # One test, or a method that the tests call: where its text opens, and the
    # reads in it.
    Test = Data.define(
      :owner, #: String
      :early, #: Array[Symbol]
      :node, #: Prism::Node
      :at, #: Integer
      :reads #: Array[Prism::InstanceVariableReadNode]
    )

    # Whether the texts leave the order of `setup` and the tests to the
    # library, and the calls of KEEPS too.
    # @rbs texts: Array[String]
    #: (Array[String]) -> bool
    def self.settled?(texts)
      named = /\bdef (?:self\.)?(?:#{Regexp.union([*KEEPS, STUB].map(&:to_s)).source})(?![\w?!=])/
      texts.none? { UNSETTLED.match?(_1) || named.match?(_1) }
    end

    # A preceding callback can throw :abort and skip every remaining
    # setup block. A tag need not be a literal, and a helper outside
    # the test file can do the throwing. Read Ruby sends and symbols,
    # so quoted tags count but comments and embedded scripts do not.
    #: (Hash[String, String]) -> bool
    def self.blocks_run?(texts)
      texts.none? do |path, text|
        next false unless text.match?(/throw|abort|set_callback/) || Outline.hides_name?(text)

        # The workspace also reads templates, shell scripts and YAML
        # fixtures. A parse failure there says nothing about callbacks.
        tree = Trees.of(text)
        next path.end_with?(".rb", ".rake", ".ru") || text.start_with?("#!/usr/bin/env ruby") unless tree.success?

        Trees.nodes(tree.value).any? do |node|
          case node
          when Prism::CallNode
            next true if node.name == :throw
            next false unless node.name == :set_callback

            event = Assigned::Code.literal_name(node.arguments&.arguments&.first)
            !event || event == :setup
          when Prism::SymbolNode, Prism::InterpolatedSymbolNode
            %w[abort throw set_callback].include?(Outline.spelled(node).to_s)
          when Prism::StringNode, Prism::InterpolatedStringNode
            %w[throw set_callback].include?(Outline.spelled(node).to_s)
          else false
          end
        end
      end
    end

    # Whether each method of a name in YIELDS that the texts define leaves
    # its block on the object that wrote it.
    # @rbs texts: Array[String]
    #: (Array[String]) -> bool
    def self.yields?(texts)
      named = /\bdef (?:self\.)?(?:#{Regexp.union(YIELDS.map(&:to_s)).source})(?![\w?!=])/
      texts.none? { _1.match?(/_(?:exec|eval)\b/) && named.match?(_1) }
    end

    # Whether a text may hold such a test.
    # @rbs text: String
    #: (String) -> bool
    def self.may?(text) = text.match?(/@\w+\s*=/)

    # @rbs @text: String
    # @rbs @tests: Array[Test]
    # @rbs @blocks: bool
    # @rbs @called: ^(String, String) -> bool
    # @rbs @yields: bool
    # @rbs @runs: Set[Symbol]

    # known says, by a class and the name of a variable of it, whether no
    # write gives it nil, and that the class is a test class which the texts
    # name nowhere else.
    # @rbs text: String
    # @rbs known: ^(String, String) -> bool
    # @rbs blocks: bool -- whether each block given to `setup` runs before the tests
    # @rbs called: ^(String, String) -> bool -- by a class and a method of it, whether code outside the class may call the method
    # @rbs yields: bool -- what `yields?` says of the app's texts
    #: (String, ^(String, String) -> bool, ?blocks: bool, ?called: ^(String, String) -> bool, ?yields: bool) -> void
    def initialize(text, known, blocks: true, called: ->(_, _) { true }, yields: false)
      @text = text
      @blocks = blocks
      @called = called
      @yields = yields
      @runs = Set.new #: Set[Symbol]
      @tests = [] #: Array[Test]
      each_class(Trees.parse(text).value, []) { |name, body| @tests.concat(tests(name, body, known)) }
    end

    # The text the checker is to read, or nil where it holds no such read.
    #: () -> String?
    def written
      return if @tests.empty?

      bytes = @text.b
      # Each read keeps its length, so the texts of the tests go in after.
      @tests.each { |test| test.reads.each { bytes[_1.location.start_offset, 1] = "_" } }
      @tests.sort_by { -_1.at }.each do |test|
        names = test.reads.map { _1.name.to_s }.uniq.sort
        bytes.insert(test.at, " #{names.map { "#{local(_1)} = (#{_1} || raise)" }.join("; ")}".b)
      end
      bytes.force_encoding(@text.encoding)
    end

    # The guard is checker input only. A case may add a call to ===.
    # It starts after the last source token of the opening line, so a
    # call written anywhere in the original text keeps its position.
    Narrowed = Data.define(
      :text, #: String
      :openings #: Hash[Integer, Integer]
    )

    class Narrowed
      #: (Integer, Integer) -> bool
      def added?(line, column)
        from = openings[line]
        !from.nil? && column >= from
      end
    end

    # Only a single write of a literal fixture lookup in this file can
    # supply a type. The caller checks its owner, fixture contract, other
    # files and the type of the assignment with the checker.
    #: (String) -> Hash[String, Prism::InstanceVariableWriteNode]
    def self.lookups(text)
      return {} if text.match?(/\b(?:instance_variable_set|remove_instance_variable|attr|attr_accessor|attr_writer|class_eval|module_eval|instance_eval)\b/)

      nodes = Trees.nodes(Trees.of(text).value)
      return {} if nodes.count { _1.is_a?(Prism::DefNode) && _1.name == :setup } > 1
      return {} if nodes.any? do |node|
        next false unless node.is_a?(Prism::CallNode) && node.name == :attr_reader

        (node.arguments&.arguments || []).any? { |arg| (Assigned::Code.literal_name(arg) || :setup) == :setup }
      end

      writes = Assigned::Code.written_names(nodes).tally
      found = {} #: Hash[String, Prism::InstanceVariableWriteNode]
      nodes.each do |write|
        next unless write.is_a?(Prism::InstanceVariableWriteNode)

        call = write.value
        next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block
        args = call.arguments&.arguments
        next unless args && args.one? && args.first.is_a?(Prism::SymbolNode)
        next unless writes[write.name] == 1

        found[write.name.to_s] = write
      end
      found
    end

    # Only an ordinary instance method of a class can be a second
    # definition of setup without also changing the callback DSL.
    #: (Array[String], ?outside: Set[String]) -> bool
    def self.fixture_callbacks?(texts, outside: Set.new)
      return false unless settled?(texts)

      texts.none? do |text|
        next true if text.match?(/\breset_callbacks\b/)
        next false unless text.match?(/\b(?:def|define_method|define_singleton_method|alias_method|alias|attr|attr_reader|attr_accessor|undef|undef_method|remove_method)\b/)

        tree = Trees.of(text)
        next true unless tree.success?

        # A macro can span lines or compute its name. Only ordinary
        # instance defs of setup may contribute to the count below.
        callbacks = %i[test before_setup run_callbacks run_setup_callbacks]
        names = Assigned::Code.defined_names(tree.value)
        next true if names.intersect?(callbacks)
        unknown, readers = class_readers(tree.value, outside)
        next true unless names.count(Assigned::Code::UNKNOWN) == unknown

        nodes = Trees.nodes(tree.value)
        methods = nodes.select { _1.is_a?(Prism::DefNode) && _1.name == :setup && !_1.receiver }
        next true unless names.count(:setup) == methods.size + readers
        next true if nodes.any? do |node|
          case node
          when Prism::UndefNode then node.names.any? { |entry| (callbacks + [:setup]).include?(Assigned::Code.literal_name(entry)) }
          when Prism::CallNode
            args = node.arguments&.arguments || []
            if %i[undef_method remove_method].include?(node.name)
              args.any? do |entry|
                name = Assigned::Code.literal_name(entry)
                !name || name == :setup || callbacks.include?(name)
              end
            elsif %i[send __send__ public_send].include?(node.name)
              %i[define_method define_singleton_method alias_method undef_method remove_method].include?(Assigned::Code.literal_name(args.first))
            end
          end
        end
        nodes.each do |node|
          next unless node.is_a?(Prism::ClassNode)

          body = node.body
          methods -= body.body if body.is_a?(Prism::StatementsNode)
        end
        !methods.empty?
      end
    end

    # A direct attr_reader :setup in a class is like a def. The lookup
    # check rejects both on the candidate, and the caller checks that
    # the class name appears only once. A computed reader might also
    # replace another callback. Allow those only on an unrelated class.
    # Count each argument the same way Assigned::Code.defined_names does.
    #: (Prism::ProgramNode, Set[String]) -> [Integer, Integer]
    def self.class_readers(tree, outside)
      unknown = 0
      readers = 0
      tree.statements.body.each do |node|
        next unless node.is_a?(Prism::ClassNode)

        body = node.body
        next unless body.is_a?(Prism::StatementsNode)

        other = outside.include?(node.constant_path.slice.delete_prefix("::"))
        body.body.each do |call|
          next unless call.is_a?(Prism::CallNode) && !call.receiver && Assigned::Code::READERS.include?(call.name)

          (call.arguments&.arguments || []).each do |arg|
            name = Assigned::Code.literal_name(arg)
            readers += 1 if name == :setup
            unknown += 1 if other && !name
          end
        end
      end
      [unknown, readers]
    end

    # A constant path can have a comment or a line break after ::.
    # Use the name Ruby parsed for both direct writes and attribute macros.
    #: (String, Set[String], String) -> bool
    def self.written_above?(text, names, name)
      return false unless text.match?(/\b(?:class|module)\b/)

      direct = text.match?(/#{Regexp.escape(name)}\b/)
      writer = name.start_with?("@") && text.match?(/\battr(?:_writer|_accessor)?\b/)
      return false unless direct || writer

      Trees.nodes(Trees.of(text).value).any? do |node|
        next false unless node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        next false unless names.include?(node.name.to_s)

        direct || attribute_writer?(node, name)
      end
    end

    # A writer can be one name among several, on another line from
    # the macro. A computed name can also designate the variable.
    #: (Prism::Node, String) -> bool
    def self.attribute_writer?(tree, name)
      Trees.nodes(tree).any? do |node|
        next false unless node.is_a?(Prism::CallNode) && %i[attr attr_accessor attr_writer].include?(node.name)

        args = node.arguments&.arguments
        next false unless args
        if node.name == :attr
          next false if args.one? && !args.first.is_a?(Prism::SplatNode)
          next false if args.last.is_a?(Prism::FalseNode)
        end
        args.any? do |arg|
          case arg
          when Prism::StringNode then "@#{arg.unescaped}" == name
          when Prism::SymbolNode then "@#{arg.unescaped}" == name
          when Prism::TrueNode then false
          else true
          end
        end
      end
    end

    # A method in a module, a class_eval or a callback can write the
    # variable on another class. An assignment inside an unrelated
    # class is local to it, but an indirect writer names no owner.
    #: (Array[String], String, Set[String]) -> bool
    def self.open_write?(texts, name, controllers)
      word = Regexp.escape(name.delete_prefix("@"))
      texts.any? do |text|
        count = text.scan(/\b(?:instance_variable_set|remove_instance_variable)\b/).size
        if count.positive?
          other = Trees.nodes(Trees.of(text).value).count do |node|
            next false unless node.is_a?(Prism::CallNode) && %i[instance_variable_set remove_instance_variable].include?(node.name)

            first = node.arguments&.arguments&.first
            first.is_a?(Prism::SymbolNode) && first.unescaped != name
          end
          next true if count != other
        end
        next true if text.match?(/\battr(?:_writer|_accessor)?\b.*\b#{word}\b/)
        if text.match?(/\battr(?:_writer|_accessor)?\b/) && text.match?(/\b(?:module|class_eval|module_eval|included|on_load)\b/)
          next true if attribute_writer?(Trees.of(text).value, name)
        end
        next false unless text.include?(name) && text.match?(/\b(?:module|class_eval|module_eval|instance_eval|instance_exec|define_method|included|on_load|extend_object)\b/)

        tree = Trees.of(text).value
        next false unless Assigned::Code.written_names(Trees.nodes(tree)).include?(name.to_sym)

        !controller_concern?(tree, texts, controllers)
      end
    end

    # A controller concern can write the same name on a controller.
    # Accept only one top-level module whose only uses are direct
    # includes in classes the boot identified as controllers.
    #: (Prism::ProgramNode, Array[String], Set[String]) -> bool
    def self.controller_concern?(tree, texts, controllers)
      mod = tree.statements.body.first
      return false unless tree.statements.body.one? && mod.is_a?(Prism::ModuleNode)
      return false unless mod.constant_path.is_a?(Prism::ConstantReadNode)
      return false if Trees.nodes(mod).any? { _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::SingletonClassNode) }

      name = mod.constant_path.slice
      mentions = texts.sum { _1.scan(/\b#{Regexp.escape(name)}\b/).size }
      return false if mentions < 2

      uses = 0
      texts.each do |text|
        next unless text.include?(name)

        Trees.of(text).value.statements.body.each do |node|
          next unless node.is_a?(Prism::ClassNode) && controllers.include?(node.constant_path.slice.delete_prefix("::"))
          body = node.body
          next unless body.is_a?(Prism::StatementsNode)

          body.body.each do |call|
            next unless call.is_a?(Prism::CallNode) && call.name == :include && call.receiver.nil?
            args = call.arguments&.arguments or next
            next unless args.all? { _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }

            uses += args.count { _1.slice == name }
          end
        end
      end
      uses == mentions - 1
    end

    # The caller supplies the single, unconditional fixture assignments
    # of setup, keyed by class and variable. Use the guards in test bodies
    # alone. In particular a helper may run before any setup has run.
    #: (Hash[[String, String], String]) -> Narrowed?
    def narrowed(types)
      bytes = @text.b
      openings = {} #: Hash[Integer, Integer]
      @tests.sort_by { -_1.at }.each do |test|
        next unless test_body(test.node)

        guard = test.node.is_a?(Prism::DefNode) ? "return" : "next"
        parts = test.reads.group_by { _1.name.to_s }.filter_map do |name, reads|
          next unless test.early.include?(name.to_sym)
          next if @text.match?(/(?<![\w@])#{Regexp.escape(local(name))}(?!\w)/)

          type = types[[test.owner, name]]
          next unless type && type.match?(/\A(?:::[A-Z]\w*)+\z/)

          reads.each { bytes[_1.location.start_offset, 1] = "_" }
          var = local(name)
          "#{var} = #{name}; case #{var}; when #{type}; else; #{guard}; end"
        end
        next if parts.empty?

        prefix = @text.byteslice(0, test.at).to_s
        openings[prefix.count("\n") + 1] = prefix.rpartition("\n").last.length
        bytes.insert(test.at, " #{parts.join("; ")}".b)
      end
      Narrowed.new(text: bytes.force_encoding(@text.encoding), openings:) unless openings.empty?
    end

    # The refusals of a nil that the checker takes back once it reads that
    # text: before holds what it said of the file, and after of the text. A
    # test with a refusal that only the text has keeps all of its own: the
    # checker gives a refused call no type, so in `@order.customer.nmae` the
    # nil may be all it speaks of.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, _1.column, _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      @tests.flat_map do |test|
        lines = test.node.location.start_line..test.node.location.end_line
        next [] if after.any? { lines.cover?(_1.line) && _1.line != lines.begin && !known.include?([_1.line, _1.column, _1.id]) }

        before.select { lines.cover?(_1.line) && ReaderTests.nil?(_1) && !left.include?([_1.line, _1.column, _1.id]) }
      end
    end

    private

    #: (String) -> String
    def local(name) = name.sub("@", "_")

    # Each class that a body of the file opens with its name, with that body.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (String, Array[Prism::Node]) -> void
    #: (Prism::Node, Array[String]) { (String, Array[Prism::Node]) -> void } -> void
    def each_class(node, nesting, &block)
      statements =
        case node
        when Prism::ProgramNode then node.statements.body
        when Prism::ClassNode, Prism::ModuleNode
          nesting = [*nesting, node.constant_path.slice.delete_prefix("::")]
          body = node.body
          body.is_a?(Prism::StatementsNode) ? body.body : []
        else []
        end #: Array[Prism::Node]
      yield nesting.join("::"), statements if node.is_a?(Prism::ClassNode)
      statements.each { each_class(_1, nesting, &block) }
    end

    # The tests of a class that read what its `setup` writes.
    # @rbs name: String
    # @rbs body: Array[Prism::Node]
    # @rbs known: ^(String, String) -> bool
    #: (String, Array[Prism::Node], ^(String, String) -> bool) -> Array[Test]
    def tests(name, body, known)
      # A module ahead of the class may have a `setup` of its own.
      return [] if body.any? { _1.is_a?(Prism::CallNode) && _1.name == :prepend }

      wrote = body.flat_map { first_writes(_1) }
      written = wrote.map(&:first).uniq
      later = later_calls(name, body)
      valued = {} #: Hash[Symbol, bool]
      @runs = body.filter_map { definition(_1) }.group_by(&:name).filter_map { |method, all| method if all.one? && all.all? { |node| calls_block?(node) } }.to_set
      body.map { definition(_1) || _1 }.filter_map do |node|
        first = node.is_a?(Prism::DefNode) ? later[node.name] : nil
        inside = test_body(node) || around_body(node) || (first && node.is_a?(Prism::DefNode) ? node.body : nil) or next
        at = open_end(node) or next
        found = [] #: Array[Prism::InstanceVariableReadNode]
        held = first ? wrote.filter_map { |variable, place| variable if place < first }.uniq : written
        reads(inside, named?(node, :setup) ? [] : held, found)
        found.select! { |read| valued.fetch(read.name) { valued[read.name] = known.call(name, read.name.to_s) } }
        taken = found.any? { |one| node.slice.match?(/(?<![\w@])#{local(one.name.to_s)}(?!\w)/) }
        Test.new(owner: name, early: written, node: node, at: at, reads: found) unless found.empty? || taken
      end
    end

    # The methods of the class that only its own tests, `setup`, `teardown`,
    # and other such methods call, each with the place of its first call
    # among what `setup` does (`place`).
    # @rbs name: String
    # @rbs body: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> Hash[Symbol, Numeric]
    def later_calls(name, body)
      return {} if body.any? { named?(_1, :setup) && _1.slice.match?(SENDS) }

      defs = body.filter_map { definition(_1) }.group_by(&:name).filter_map do |method, all|
        node = all.first or next
        [method, node] if all.one? && node.receiver.nil? && node.body && !test_body(node) && !around_body(node) && !@called.call(name, method.to_s)
      end.to_h
      spelled = defs.to_h do |method, node|
        places = [] #: Array[Integer]
        @text.b.scan(/(?<![\w@$])#{Regexp.escape(method.to_s).b}(?![\w?!])/n) { places << ::Regexp.last_match&.begin(0).to_i }
        [method, places - [node.name_loc.start_offset]]
      end.reject { |_, places| places.empty? }
      first = spelled.transform_values { Float::INFINITY } #: Hash[Symbol, Numeric]
      loop do
        found = spelled.to_h do |method, places|
          [method, places.map do |at|
            around = body.find { at.between?(_1.location.start_offset, _1.location.end_offset) }
            around ? first.fetch(definition(around)&.name || :"") { place(around, at) } : -1
          end.min || -1] #: [Symbol, Numeric]
        end
        break if found == first

        first = found
      end
      first.reject { |_, at| at.negative? }
    end

    # The def that a statement of a class body is, or that it gives to
    # `private`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::DefNode?
    def definition(node)
      given = node.arguments&.arguments || [] if node.is_a?(Prism::CallNode) && node.name == :private && node.receiver.nil?
      node = given.first if given&.one?
      node if node.is_a?(Prism::DefNode)
    end

    # Whether a method of the class does nothing with its block but to call
    # it, so that it runs on the object that wrote it.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def calls_block?(node)
      block = node.parameters&.block
      return false if node.receiver || node.parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode) || (block && block.name.nil?)

      waiting = [node.body].compact #: Array[Prism::Node]
      while (one = waiting.shift)
        case one
        when Prism::SuperNode, Prism::ForwardingSuperNode then return false
        when Prism::LocalVariableReadNode then return false if one.name == block&.name
        when Prism::CallNode then return false if one.name == :binding
        end
        below = one.compact_child_nodes
        below -= [one.receiver] if one.is_a?(Prism::CallNode) && one.name == :call && one.receiver.is_a?(Prism::LocalVariableReadNode)
        waiting.concat(below)
      end
      true
    end

    # Where a place of the text comes among what `setup` does: its offset in a
    # block of `setup`, more than any of them in the def, which runs last, and
    # without end in a test. -1 where nothing says that it comes later than
    # `setup`.
    # @rbs node: Prism::Node -- the statement of the class body that holds it
    # @rbs at: Integer
    #: (Prism::Node, Integer) -> Numeric
    def place(node, at)
      return Float::INFINITY if test_body(node) || named?(node, :teardown)
      return -1 unless named?(node, :setup)
      return at + @text.bytesize if node.is_a?(Prism::DefNode)

      given = node.arguments&.arguments || [] if node.is_a?(Prism::CallNode)
      given&.all?(Prism::SymbolNode) ? at : -1
    end

    # The variables that `setup` writes before the test, whatever it does,
    # each with the place where its write ends.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[[Symbol, Numeric]]
    def first_writes(node)
      body =
        case node
        when Prism::DefNode then node.body if node.name == :setup && node.receiver.nil? && node.parameters.nil?
        when Prism::CallNode
          block = node.block
          block.body if @blocks && node.name == :setup && node.receiver.nil? && node.arguments.nil? && block.is_a?(Prism::BlockNode) && block.parameters.nil?
        end
      return [] unless body.is_a?(Prism::StatementsNode)

      body.body.take_while { !leaves?(_1) }.filter_map { [_1.name, place(node, _1.location.end_offset)] if _1.is_a?(Prism::InstanceVariableWriteNode) }
    end

    # Whether a statement may end the body it is in with no error.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node)
      [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].include?(node.class) || (node.is_a?(Prism::CallNode) && node.name == :throw) || node.compact_child_nodes.any? { leaves?(_1) }
    end

    # What a test runs: the body of a `test` block or of a `test_` def.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def test_body(node)
      case node
      when Prism::DefNode then node.body if node.name.start_with?("test_") && node.receiver.nil? && node.parameters.nil?
      when Prism::CallNode
        block = node.block
        block.body if node.name == :test && node.receiver.nil? && block.is_a?(Prism::BlockNode) && block.parameters.nil?
      end
    end

    # What runs before or after a test on the test itself: the body of a
    # `setup` or a `teardown`, as a def or as a block.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def around_body(node)
      return unless named?(node, :setup) || named?(node, :teardown)

      case node
      when Prism::DefNode then node.body if node.parameters.nil?
      when Prism::CallNode
        block = node.block
        block.body if block.is_a?(Prism::BlockNode) && block.parameters.nil?
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def named?(node, name) = (node.is_a?(Prism::DefNode) || node.is_a?(Prism::CallNode)) && node.name == name && node.receiver.nil?

    # The place at the end of the line that a test opens on, where nothing
    # but the opening is on it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Integer?
    def open_end(node)
      at = if node.is_a?(Prism::DefNode) then (node.rparen_loc || node.name_loc).end_offset if node.end_keyword_loc
           elsif node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode) then node.block.opening_loc.end_offset
           end
      at if at && @text.byteslice(at..).to_s.match?(/\A[ \t]*\r?\n/)
    end

    # Whether the block of a call runs on the test, now or later.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def keeps?(node)
      receiver = node.receiver
      return KEEPS.include?(node.name) || @runs.include?(node.name) if receiver.nil?
      return true if (@yields && YIELDS.include?(node.name)) || (THREADS.include?(node.name) && receiver.slice == "Thread")

      node.name == STUB && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
    end

    # The reads that run on the test and that a value reaches: held names the
    # variables that hold one when the node starts.
    # @rbs node: Prism::Node
    # @rbs held: Array[Symbol]
    # @rbs found: Array[Prism::InstanceVariableReadNode]
    #: (Prism::Node, Array[Symbol], Array[Prism::InstanceVariableReadNode]) -> void
    def reads(node, held, found)
      case node
      when Prism::InstanceVariableReadNode then found << node if held.include?(node.name)
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::EmbeddedVariableNode, Prism::LambdaNode then return
      when Prism::StatementsNode
        node.body.each do |one|
          reads(one, held, found)
          held |= [one.name] if one.is_a?(Prism::InstanceVariableWriteNode)
        end
        return
      when Prism::IfNode
        reads(node.predicate, held, found)
        node.statements&.then { reads(_1, held | shown(node.predicate), found) }
        node.subsequent&.then { reads(_1, held, found) }
        return
      when Prism::AndNode
        reads(node.left, held, found)
        reads(node.right, held | shown(node.left), found)
        return
      when Prism::CallNode
        block = node.block
        node.compact_child_nodes.each { reads(_1, held, found) unless _1.equal?(block) && block.is_a?(Prism::BlockNode) && !keeps?(node) }
        lambdas = node.receiver.nil? && KEEPS.include?(node.name) ? node.arguments&.arguments : nil
        lambdas&.each { |one| reads(one.body, held, found) if one.is_a?(Prism::LambdaNode) && one.body }
        return
      end
      node.compact_child_nodes.each { reads(_1, held, found) }
    end

    # The variables that hold a value where the condition is true.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def shown(node)
      case node
      when Prism::InstanceVariableReadNode then [node.name]
      when Prism::AndNode then shown(node.left) | shown(node.right)
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? shown(body.body.first || raise) : []
      else []
      end
    end
  end
end
