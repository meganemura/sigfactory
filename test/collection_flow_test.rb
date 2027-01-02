# frozen_string_literal: true
require "test_helper"

class CollectionFlowTest < Minitest::Test
  def test_a_parameter_can_hold_a_literal_returned_by_another_method
    texts = { "a.rb" => <<~RUBY }
      class Shelf
        def pair = [1, 2]
        def get = one(pair)
        private def one(p)
          poke(p)
          p[1]
        end
        def poke(p) = p[1] = "x"
      end
    RUBY
    flow = Sigfactory::CollectionFlow.new(Sigfactory::Assigned::Code.new(texts), texts:)
    assert_includes flow.defs, ["a.rb", 4]
  end

  def test_a_write_in_a_parent_without_a_collection_literal_reaches_the_child
    texts = { "a.rb" => <<~RUBY }
      class Desk
        def write(x) = @xs << x
      end
      class Child < Desk
        def initialize = @xs = []
        def read = @xs.last
      end
    RUBY
    code = Sigfactory::Assigned::Code.new(texts)
    assert_empty Sigfactory::CollectionFlow.new(code, texts:).lines
    related = { "::Child" => ["::Desk"] }
    flow = Sigfactory::CollectionFlow.new(code, {}, related, texts:)
    assert_includes flow.lines, ["a.rb", 6]
  end

  def test_reuse_requires_the_same_positive_and_negative_answers
    texts = { "a.rb" => "class Desk\n def read\n  x = load_data\n  x << 1\n  x\n end\nend\n" }
    code = Sigfactory::Assigned::Code.new(texts)
    initial = Sigfactory::CollectionFlow::UNTYPED
    unused = ["a.rb", 9, "elsewhere", :gives]
    assignment = ["a.rb", 3, 2]
    argument = ["a.rb", 4, "<<", 0]
    flow = Sigfactory::CollectionFlow.new(code, texts:)
    assert flow.same_answers?(initial.with(flat: Set[unused]))
    refute flow.same_answers?(initial.with(flat: Set[assignment]))
    refute flow.same_answers?(initial.with(flat: Set[argument]))
    refute flow.same_answers?(initial.with(rows: { ["a.rb", 4, "<<"] => 2 }))
    refute flow.same_answers?(initial.with(stores: Set[["a.rb", 4, "<<"]]))

    typed = initial.with(flat: Set[assignment])
    known = Sigfactory::CollectionFlow.new(code, texts:, typed:)
    assert known.same_answers?(typed.with(flat: Set[assignment, unused]))
    refute known.same_answers?(initial)
  end

  # `Array(1)` gives a tuple, and `minmax` one of members that may be nil.
  def test_a_tuple_and_a_record_are_collections
    ["::Array[::Integer]", "[ ::Integer ]", "[::Integer, ::String]", "([::Integer] | nil)", "{ a: ::Integer }", "::Hash[::Symbol, untyped]", "::Cell[::Integer]", "[untyped, untyped]"].each { assert_match Sigfactory::CollectionFlow::COLLECTION, _1 }
    ["::Integer", "[]", "::Array[untyped]", "::Hash[untyped, untyped]", "::Order::Relation[::Order]", "singleton(::Box)", "::Range[::Integer]"].each { refute_match Sigfactory::CollectionFlow::COLLECTION, _1 }
  end

  # A store gives the list back, so a block that ends with one hands the list
  # on, unless the last check knew the iterator as Ruby's own. The rounds
  # start with no call, and that says nothing of the iterators.
  def test_what_the_last_check_said_of_an_iterator_stands
    each = ["a.rb", 3, "each"]
    known = Sigfactory::CollectionFlow::UNTYPED.with_more(Sigfactory::CollectionFlow::UNTYPED.with(drops: Set[each]))
    assert_includes known.drops, each
    refute_includes known.with_more(Sigfactory::CollectionFlow::UNTYPED).drops, each
  end

  # `rows[3] = row` leaves nil in the places before it in a shorter list.
  def test_a_store_at_a_place_of_a_list_may_leave_nil_in_others
    stores = lambda do |receiver, name, *given|
      call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name:, kind: "typed", receiver: "lvar", receiver_type: receiver, reached: ["::Array##{name}"], arguments: given.map { ["send", _1] }, keywords: {}, spread: nil)
      Sigfactory::CollectionFlow.typed([], [], [call]).stores.any?
    end
    refute stores.("::Array[::Integer]", "[]=", "::Integer", "::Integer")
    refute stores.("::Array[::Array[::Integer | nil]]", "[]=", "::Integer", "::Array[::Integer | nil]")
    assert stores.("::Array[::Integer | nil]", "[]=", "::Integer", "::Integer")
    assert stores.("::Array[::Integer?]", "[]=", "::Integer", "::Integer")
    assert stores.("::Hash[::Integer, ::Integer]", "[]=", "::Integer", "::Integer")
    assert stores.("::Array[::Integer]", "<<", "::Integer")
  end

  # A store in a list that a literal made counts as a change, but for one
  # whose type the checker read in a note.
  def test_a_store_in_a_noted_list_is_held_to_the_note
    texts = { "a.rb" => "class Desk\n  def read\n    rows = []\n    rows << 1\n    rows.last\n  end\nend\n" }
    code = Sigfactory::Assigned::Code.new(texts)
    typed = Sigfactory::CollectionFlow::UNTYPED.with(stores: Set[["a.rb", 4, "<<"]], locals: Set[["a.rb", 3, 4]], rows: { ["a.rb", 4, "<<"] => 1 })
    assert_includes Sigfactory::CollectionFlow.new(code, texts:, typed:).doubtful.keys, ["a.rb", 2]
    assert_empty Sigfactory::CollectionFlow.new(code, texts:, typed:, filled: Set[["a.rb", 3, 4]]).doubtful
    refused = typed.with(stores: Set.new, refused: typed.stores)
    assert_includes Sigfactory::CollectionFlow.new(code, texts:, typed: refused, filled: Set[["a.rb", 3, 4]]).doubtful.keys, ["a.rb", 2]
  end

  def test_each_target_of_a_multiple_assignment_with_its_element
    pairs = lambda do |text|
      node = Prism.parse(text).value.statements.body.first
      Sigfactory::CollectionFlow.written_targets(node).to_h { |target, value| [target.name, value&.slice] }
    end
    assert_equal({ "@a": "[1]", b: "2" }, pairs.("@a, b = [1], 2"))
    assert_equal({ a: "1", "@b": "[2]", c: "3" }, pairs.("a, (@b, c) = 1, [[2], 3]"))
    assert_equal({ a: "1", b: "x", "@c": nil }, pairs.("a, (b, @c) = 1, [x]"))
    assert_equal({ a: "[1]" }, pairs.("a, = [1], 2"))
    ["@a, b = pair", "@a, b = *pair", "@a, b = 1, *pair", "@a, *b = 1, 2", "*@a, b = 1, 2"].each { assert_equal({ "@a": nil, b: nil }, pairs.(_1), _1) }
    assert_equal({ a: "1" }, pairs.("a, self.b, c[0], $d = 1, 2, 3, 4"))
  end

  # The checker says that `x` holds the value of `x ||= value`, though it may
  # hold what it held before: each name that takes it is no surer.
  def test_the_names_that_carry_a_local_that_a_memo_keeps
    carried = lambda do |body|
      nodes = [Prism.parse("def go(x)\n  x ||= 1\n#{body}\nend").value.statements.body.first]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      found = Sigfactory::CollectionFlow.carried(nodes)
      found && %i[a b c @d].select { |name| nodes.any? { |node| found.include?(node) && node.respond_to?(:name) && node.name == name } }
    end
    { "a = 1; b = a" => [], "a = x" => %i[a], "a = 1; b = a; a = x" => %i[a b], "a = [1]; a[0] = x" => %i[a], "fill(a = 1, x)" => %i[a], "[x].each { |a| b = 1 }" => %i[a b], "a = 1; a = 2 if x.zero?" => %i[a], "a, b = 1, x" => %i[a b],
      "a = 1; yield(a, x)" => %i[a], "b = 3; a = b; a << x; c = 1" => %i[a b], "a[0], c = x, 1; b = 1" => %i[c], "[x].each { b = _1 }" => %i[b], "@d = x; b = @d; c = 1" => %i[b @d], "case x\nin [a] then b = 1\nend" => %i[a b], "a = 1 if b = 2" => [] }.each { |body, names| assert_equal names, carried.(body), body }
    ["return 1 if x.zero?", "raise unless x", "@d ||= 1", "binding", "eval(\"a = x\")", "send(:go, x)", "loop { break if x }"].each { |body| assert_nil carried.(body), body }
  end

  # A class below an Array gives its elements a type that its name does not
  # say. One that stands beside a collection in a union is not shown to be.
  def test_a_class_is_a_collection_where_a_call_on_it_alone_reaches_one
    holds = lambda do |receiver|
      call = Sigfactory::Parameters::Call.new(**Sigfactory::Parameters::Call.members.to_h { [_1, nil] }, path: "a.rb", line: 1, name: "size", kind: "typed", receiver_type: receiver, reached: ["::Array#size", "::String#size"], arguments: [], keywords: {})
      Sigfactory::CollectionFlow.holding([call])
    end
    assert_match holds.("::Ids"), "::Ids"
    assert_match holds.("(::Ids | nil)"), "(::Integer | ::Ids)"
    ["(::Array[::Tag] | ::String)", "(::Array[untyped] | ::String)", "([::Tag] | ::String)", "({ a: ::Tag } | ::String)"].each { refute_match holds.(_1), "::String", _1 }
    assert_match holds.("(::ArrayLike | ::Ids)"), "::Ids"
  end

  # An object of the app gets each element in its own `==`, and the list
  # itself where the list is what is compared.
  def test_a_call_that_hands_an_element_to_what_it_is_given
    pairs = "::Array[[::Integer, ::Float]]"
    asked = [[:include?, pairs, "::Cut"], [:|, pairs, "(::Array[T(9)] | ::_ToAry[T(9)])"], [:any?, pairs, "untyped"], [:==, "::Array[::String]", "::Array[::Cut]"], [:key?, "::Hash[[::Integer, ::Float], ::String]", "::Cut"],
             [:value?, "::Hash[::Symbol, ::Array[::String]]", "::Cut"], [:include?, pairs, "::Date::Error"]]
    asked.each { |name, receiver, given| assert Sigfactory::CollectionFlow.asks?(name, receiver, [given]), [name, receiver, given].inspect }
    left = [[:include?, pairs, "[::Integer, ::Float]"], [:first, pairs, "::int"], [:include?, "::Array[::String]", "::Cut"], [:[], "::Hash[::Cut, [::Integer, ::Float]]", "::Cut"], [:join, "::Array[::Array[::String]]", "::string"],
            [:==, "::Array[::String]", "({ a: ::Integer, b?: :c } | \"::Cut\" | nil)"], [:==, "::String", "::Cut"]]
    left.each { |name, receiver, given| refute Sigfactory::CollectionFlow.asks?(name, receiver, [given]), [name, receiver, given].inspect }
  end

  # The checker keeps the element type of a Set that takes an untyped value
  # in, and says nothing of what `set |= given` is given.
  def test_what_a_set_takes_in_unseen
    call = lambda do |name, receiver, given|
      Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: name, kind: "typed", receiver: "set", receiver_type: receiver, reached: ["::Set##{name}"], arguments: [[nil, given]], keywords: {}, spread: nil)
    end
    refused = ->(*rows) { Sigfactory::CollectionFlow.typed([], [], rows).refused.map(&:last) }
    %w[| + ^ union merge replace].each { assert_equal [_1], refused.(call.(_1, "::Set[::Integer]", "::Array[untyped]")), _1 }
    assert_empty refused.(call.("|", "::Set[::Integer]", "::Array[::Integer]"), call.("-", "::Set[::Integer]", "untyped"), call.("+", "::Integer", "untyped"), call.("+", "::Array[::Integer]", "::Array[untyped]"))
    # One that the checker refuses, or whose arguments it does not say.
    assert_equal %w[| merge], refused.(call.("|", "::Set[::Integer]", "::Array[::String]").with(kind: "error"), call.("merge", "::Set[::Integer]", "::Array[::Integer]").with(spread: "*"))
    write = ->(type) { Sigfactory::Reassigned::LocalWrite.new(**Sigfactory::Reassigned::LocalWrite.members.to_h { [_1, nil] }, path: "a.rb", line: 1, column: 0, type: type) }
    assert_equal %w[|= += ^=], Sigfactory::CollectionFlow.typed([write.("::Set[::Integer]")], [], []).refused.map(&:last)
    assert_empty Sigfactory::CollectionFlow.typed([write.("::Array[::Integer]"), write.("::Integer")], [], []).refused
  end

  def test_a_def_of_the_classes_own_object_is_read
    texts = { "a.rb" => "class Q\n  def self.get\n    x = [1]\n    x << \"a\"\n    x.last\n  end\n  def self.size = [1].size\n  class << self\n    def other = (x = [1]; x << 2; x.last)\n  end\nend\n" }
    code = Sigfactory::Assigned::Code.new(texts)
    assert_equal [["a.rb", 2], ["a.rb", 9]], Sigfactory::CollectionFlow.new(code, texts:).doubtful.keys
    listed = [*code.classes.values, *code.modules.values].flat_map { _1.defs.values }
    assert_equal({ ["::Q", true] => %i[get size other] }, Sigfactory::CollectionFlow.unlisted(texts, listed).transform_values { |defs| defs.map { _1.node.name } })
  end

  # A block that may run on any object changes a variable of any class.
  def test_the_variables_a_moved_block_names
    moved = ->(text) { Sigfactory::CollectionFlow.moved({ "a.rb" => text }).to_a }
    ["o.instance_eval { @k << 1 }", "ADD = -> { @k << 1 }", "ADD = lambda { x = @k }", "Proc.new { @k.push(1) }", "define_method(:a) { [1].each { @k << _1 } }", "K.class_eval { def a = @k << 1 }"].each { assert_equal ["@k"], moved.(_1), _1 }
    ["[1].each { @k << _1 }", "@k << 1", "@k.instance_eval { size }"].each { assert_empty moved.(_1), _1 }
  end

  # The values and the receivers of which the checker says that they hold no
  # collection.
  def test_what_holds_no_collection
    call = lambda do |receiver, name = "push", arguments: [], reached: ["::Box##{name}"], spread: nil|
      Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name:, kind: "typed", receiver: "lvar", receiver_type: receiver, reached:, arguments:, keywords: {}, spread:)
    end
    flat = lambda do |*calls|
      Sigfactory::CollectionFlow.typed([], [], calls, ->(name) { name == "::Pushes" }, ->(name) { name == "::Order" }).flat.filter_map { |place| place.last if place.first == "a.rb" }
    end
    assert_equal [:one], flat.(call.("::Box"))
    assert_equal %i[on each one], flat.(call.("::Order"))
    assert_equal %i[on each one], flat.(call.("(::Order::ActiveRecord_Relation | nil)"))
    assert_equal %i[on value each one], flat.(call.("::String"))
    # The type of a request's parameters says nothing of what they hold.
    assert_equal %i[on each one], flat.(call.("::ActionController::Parameters", "permit"))
    assert_equal %i[on each one], flat.(call.("(::Sigfactory::RouteParameters::OrdersController | nil)", "permit"))
    # Any of these may be a list, or have the methods of one.
    ["::Object", "::Pushes", "::Array[::Integer]", "untyped", "(::Box | ::Array[::Integer])", "::Other::ActiveRecord_Relation"].each { |type| refute_includes flat.(call.(type)), :on, type }
    ["::Object", "::Pushes", "::Array[::Integer]", "untyped", "(::Box | ::Array[::Integer])"].each { |type| refute_includes flat.(call.(type)), :one, type }
    assert_empty flat.(call.("::Box", reached: []))
    # One call of the name on the line says nothing of the other.
    assert_empty flat.(call.("::Box"), call.("::Array[::Integer]"))
    assert_equal [:one, 0], flat.(call.("::Box", arguments: [["lvar", "::Integer"], ["lvar", "::Array[::Integer]"]]))
    assert_empty flat.(call.("::Box", spread: "splat")) & [0]
    assert_includes flat.(call.("::Array[::Integer]", "each")), :each
    refute_includes flat.(call.("::Array[::Integer]", "each_slice")), :each
  end

  # A call on a union of a String and a list reaches a method of each, and
  # says of no String that it is a list. A class whose call reaches Array's
  # own method is below it.
  def test_a_string_beside_a_list_is_no_list
    call = lambda do |receiver, *reached|
      Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "size", kind: "typed", receiver: "lvar", receiver_type: receiver, reached: reached, arguments: [], keywords: {}, spread: nil)
    end
    refute_match Sigfactory::CollectionFlow.holding([call.("(::String | ::Array[::Integer])", "::String#size", "::Array#size")]), "::String"
    assert_match Sigfactory::CollectionFlow.holding([call.("(::Ids | ::String)", "::Array#size", "::String#size")]), "::Ids"
    assert_match Sigfactory::CollectionFlow.holding([call.("(::Array[::Integer] | ::Ids)", "::Array#size")]), "::Ids"
  end

  def test_elements_and_data
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Same
          def add(x)
            scopes.itself << x
          end
          def last = scopes.last
          private
          def scopes
            @scopes ||= [nil]
          end
        end
        class Chain
          def add(x)
            copy = scopes.then { |s| s }
            copy << x
          end
          def last = scopes.last
          private
          def scopes
            @scopes ||= [nil]
          end
        end
        class Hidden
          def add(x)
            scopes.tap { |a| a << x }
          end
          def last = scopes.last
          private
          def scopes
            @scopes ||= [nil]
          end
        end
        class Sample
          def escape(target)
            target.consume(stack)
          end
          def latest = stack.last
          def stack
            @stack ||= [nil]
          end
          def enter(value)
            scopes.push(value)
            scopes << :frame
          end

          def enter_alias(value)
            items = scopes
            items << value
            "done"
          end

          def current_scope
            scope = scopes.last
            [nil, :frame].include?(scope) ? "document" : scope
          end

          def save(request)
            data = { count: 1, discriminator: request.id }
            annotate(request, data)
          end

          def extract_string(range, scanner)
            result = nil
            begin
              encoding = scanner.string.encoding
              scanner.string.force_encoding("ASCII-8BIT")
              result = scanner.string[range].force_encoding(encoding)
            ensure
              scanner.string.force_encoding(encoding)
            end
            result
          end

          def fixed
            [1, 2]
          end

          private

          def scopes
            @scopes ||= [nil]
          end

          def annotate(request, data)
            request.env[:data] = data
          end
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      path = File.join(root, "sig/sigfactory/sample.rbs")
      text = File.read(path)
      %w[same chain].each do |name|
        generated = File.read(File.join(root, "sig/sigfactory/#{name}.rbs"))
        assert_match(/def last: .* -> untyped$/, generated)
        refute_match(/@scopes: (?!::Array\[untyped\]$)/, generated)
      end
      hidden = File.read(File.join(root, "sig/sigfactory/hidden.rbs"))
      assert_match(/def last: .* -> untyped$/, hidden)
      assert_match(/def add: .* -> ::Array\[untyped\]$/, hidden)
      assert_match(/@scopes: ::Array\[untyped\]$/, hidden)
      refute_match(/@stack: (?!::Array\[untyped\]$)/, text)
      assert_match(/def latest: .* -> untyped$/, text)
      assert_match(/def enter_alias: .* -> ::String$/, text)
      assert_match(/def extract_string: .* -> untyped$/, text)
      refute_match(/@scopes: (?!::Array\[untyped\]$)/, text)
      assert_match(/def fixed: .* -> ::Array\[::Integer\]$/, text)
      assert_match(/def scopes: .* -> ::Array\[untyped\]$/, text)
      assert_match(/def current_scope: .* -> untyped$/, text)
      assert_match(/def annotate: \(::Sigfactory::_Needs_env request, untyped data\)/, text)
    end
  end

  def test_arguments_across_methods
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Sample
          def current_scope
            scope = scopes.last
            [nil, :frame].include?(scope) ? "document" : scope
          end

          def add_item(value)
            mutate(scopes, value)
          end

          def fresh(value)
            append(list: [nil], item: value)
          end

          def record(request)
            data = { count: 1, discriminator: request.id }
            keyword(data: data)
          end

          def known
            count = 2
            data = { count: count, other: 1 }
            show(data)
          end

          def changed
            count = 2
            data = { count: count, other: 1 }
            data[:other] = external
            after_write(data)
          end

          def unknown
            count = 2
            count = external
            data = { count: count, other: 1 }
            other(data)
          end

          private

          def append(list:, item:)
            list << item
          end

          def after_write(data)
            data
          end

          def other(data)
            data
          end

          def show(data)
            data
          end

          def keyword(data:)
            data
          end

          def mutate(list, item)
            list.push(item)
          end

          def scopes
            @scopes ||= [nil]
          end
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      path = File.join(root, "sig/sigfactory/sample.rbs")
      text = File.read(path)
      refute_match(/@scopes: (?!::Array\[untyped\]$)/, text)
      assert_match(/def fresh: .* -> ::Array\[untyped\]$/, text)
      assert_match(/def append: \(list: ::Array\[untyped\], item: untyped\)/, text)
      assert_match(/def mutate: \(::Array\[untyped\] list, untyped item\)/, text)
      assert_match(/def current_scope: .* -> untyped$/, text)
      assert_match(/def keyword: \[Value\] \(data: Value\)/, text)
      assert_match(/def record: .* -> untyped$/, text)
      assert_match(/def after_write: \[Value\] \(Value data\)/, text)
      assert_match(/def other: \[Value\] \(Value data\)/, text)
      assert_match(/def known: .* -> ::Hash\[::Symbol, ::Integer\]$/, text)
      assert_match(/def show: \(::Hash\[::Symbol, ::Integer\] data\)/, text)
    end
  end
  def test_flattened_and_sent_mutations
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Sample
          def flat
            a = [[1]]
            a.flatten!
            a
          end

          def sent
            a = [1]
            a.send(:<<, "s")
            a
          end

          def named(name)
            a = [1]
            a.public_send(name, "s")
            a
          end

          def read
            a = [1]
            a.send(:first)
            a
          end
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      assert_match(/def flat: .* -> untyped$/, text)
      assert_match(/def sent: .* -> untyped$/, text)
      assert_match(/def named: .* -> untyped$/, text)
      # named sends a name the text does not give to a literal, which may be
      # instance_eval of a string that defines any method, so read keeps no
      # result that a library signature gives.
      assert_match(/def read: .* -> untyped$/, text)
    end
  end
  # A collection that no name of the def holds.
  def test_a_collection_changed_in_the_block_that_has_it
    changed = ["{ a: 1 }.tap { |h| h.default = \"s\" }[:c]", "{ a: 1 }.tap { it.default = \"s\" }[:c]", "[1].tap { |l| l.send(:push, \"s\") }.last",
               "[1].tap(&method(:fill)).last", "[1].instance_eval { push(\"s\"); self }.last", "[1, 2].first(limit).tap { it.push(\"s\") }.last"]
    # An argument that holds no list leads to none.
    kept = ["[1].tap { |l| l.size }.last", "[1].tap(&:size).last", "(limit if rand > 2)"]
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), "class Sample\n#{[*changed, *kept].each_with_index.map { |code, at| "  def at#{at} = #{code}\n" }.join}\n  def limit = 2\n  private\n\n  def fill(list) = list.push(\"s\")\nend\n")
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      changed.each_with_index { |code, at| assert_match(/def at#{at}: .* -> untyped$/, text, code) }
      kept.each_with_index { |code, at| assert_match(/def at#{changed.size + at}: .* -> \(::Integer \| nil\)$/, text, code) }
    end
  end

  def test_a_hash_literal_changed_through_another_name
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Sample
          def kept
            h = { "a" => 1 }
            h["a"]
          end

          def copied(x)
            h = { "a" => 1 }
            g = h
            g["b"] = x
            h["b"]
          end

          def passed
            h = { "a" => 1 }
            put(h)
            h["b"]
          end

          def held(x)
            h = { "a" => 1 }
            [h].each { |y| y["b"] = x }
            h["b"]
          end

          def nested(x)
            h = { "a" => [1] }
            h.each_value { |v| v << x }
            h["a"]
          end

          def yielded
            h = { "a" => 1 }
            yield h
            h["b"]
          end

          def framed
            h = { "a" => 1 }
            binding.local_variable_get(:h)["b"] = "s"
            h["b"]
          end

          def put(h) = h["b"] = "s"
        end
        class Kept
          def initialize = @h = { "a" => 1 }
          def add(x) = @h["b"] = x
          def get = @h["b"]
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      text = Dir[File.join(root, "sig/sigfactory/*.rbs")].sort.map { File.read(_1) }.join
      assert_match(/def kept: .* -> \(::Integer \| nil\)$/, text)
      %w[copied passed held nested yielded framed get].each { assert_match(/def #{_1}: .* -> untyped$/, text) }
    end
  end
  def test_a_collection_handed_out_or_reached_by_reflection
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Stored
          def get
            h = { "a" => 1 }
            m = h.method(:store)
            m.call("b", "s")
            h["b"]
          end
        end
        class Defaulted
          def get
            h = { "a" => 1 }
            h.default_proc = proc { |hh, k| hh[k] = "s" }
            h["b"]
          end
        end
        class Handed
          def initialize = @h = { "a" => 1 }
          def table = @h
          def get = @h["b"]
        end
        class Read
          attr_reader :h
          def initialize = @h = { "a" => 1 }
          def get = @h["b"]
        end
        class Base
          def add(x) = @a << x
        end
        class Sub < Base
          def initialize = @a = [1]
          def get = @a.last
        end
        module Adder
          def put(x) = @m << x
        end
        class Mixed
          include Adder
          def initialize = @m = [1]
          def get = @m.last
        end
        class Reflected
          def initialize = @h = { "a" => 1 }
          def get = @h["b"]
        end
        class Kept
          def initialize = @h = { "a" => 1 }
          def get = @h["b"]
          def size = @h.size
          private
          def table = @h
        end
      APP
      File.write(File.join(root, "lib/poke.rb"), "class Poke\n  def run(q) = q.instance_variable_get(:@g)\nend\n")
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      methods = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      type = ->(owner) { methods.find { _1["owner"] == owner && _1["name"] == "get" }.fetch("type") }
      %w[::Stored ::Defaulted ::Handed ::Read ::Sub ::Mixed].each { assert_nil type.(_1), _1 }
      # A hash is kept only where no text reads a variable by reflection
      # and every read of it is one that returns no hash.
      assert_nil type.("::Kept")
      assert_nil type.("::Reflected")
      File.write(File.join(root, "lib/poke.rb"), "class Poke\n  def run(q, n) = q.instance_variable_get(n)\nend\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      methods = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      assert_nil type.("::Reflected")
      assert_nil type.("::Kept")
    end
  end
  # The shapes a hash in an instance variable keeps its type in: written
  # as a literal of literals, read only by calls that return no hash, in
  # texts with no reflection. Any other read or write leaves it untyped.
  def test_a_hash_keeps_its_type_only_in_the_listed_shapes
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Held
          def initialize = @held = { "a" => 1 }
          def get = @held["b"]
          def size = @held.size
        end
        class Duped
          def initialize = @duped = { "a" => 1 }
          def get = @duped["b"]
          def copy = @duped.dup
        end
        class Stored
          def initialize = @stored = { "a" => 1 }
          def get = @stored["b"]
          def put(k) = @stored[k] = 2
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      methods = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      type = ->(owner) { methods.find { _1["owner"] == owner && _1["name"] == "get" }.fetch("type") }
      assert_equal "::Integer | nil", type.("::Held")
      assert_nil type.("::Duped")
      assert_nil type.("::Stored")
    end
  end

  def test_a_private_reader_reached_through_a_block_or_made_public
    [
      "class Poke\n  def run(q) = q.instance_eval { table }[\"b\"] = \"s\"\nend\n",
      "class Poke\n  def run(q) = q.class.send(:public, *q.class.private_instance_methods(false))\nend\n",
      "class Q\n  public(*private_instance_methods(false))\nend\n",
      "class Poke\n  def run(q)\n    q.define_singleton_method(:t2) { table }\n    q.t2[\"b\"] = \"s\"\n  end\nend\n",
      "class Poke\n  def run(q)\n    q.extend(Module.new { def t2 = table })\n    q.t2[\"b\"] = \"s\"\n  end\nend\n",
      "class Poke\n  def run(q)\n    Q.send(:alias_method, :dsm, :define_singleton_method)\n    q.dsm(:t2) { table }\n    q.t2[\"b\"] = \"s\"\n  end\nend\n",
      "module M2\n  def t2 = table\nend\nclass Poke\n  def run(q)\n    q.extend(M2)\n    q.t2[\"b\"] = \"s\"\n  end\nend\n"
    ].each do |poke|
      Dir.mktmpdir do |root|
        FileUtils.mkdir_p(File.join(root, "lib"))
        File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
        File.write(File.join(root, "lib/sample.rb"), "class Q\n  def initialize = @h = { \"a\" => 1 }\n  def get = @h[\"b\"]\n  private def table = @h\nend\n")
        File.write(File.join(root, "lib/poke.rb"), poke)
        status, _, err = Shop.sigfactory(root, "init")
        assert_equal 0, status, err
        File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
        status, _, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
        methods = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
        assert_nil methods.find { _1["owner"] == "::Q" && _1["name"] == "get" }.fetch("type"), poke
      end
    end
  end
# Forwardable reads its accessor by name, so a symbol or string that
# names the variable hands the hash out with no read in the text, and a
# delegator whose accessor the text does not spell may name any.
def test_a_name_of_the_variable_hands_the_hash_out
  held = ->(line) { Sigfactory::CollectionFlow.held_hashes(["class Q\n  def initialize = @h = { \"a\" => 1 }\n  def get = @h[\"b\"]\n  #{line}\nend\n"]).first }
  assert_equal Set["@h"], held.("def size = @h.size")
  ["def_delegator :@h, :store", "def_delegator \"@h\", :store", "def_delegators :@h, :merge!",
   "instance_delegate [:store] => :@h", "delegate :store, to: :@h", "def_delegator accessor, :store",
   "instance_delegate [:store] => accessor", "def_delegator :\"@\#{name}\", :store"].each do |line|
    assert_empty held.(line), line
  end
end


  # A string of bytes that are not valid UTF-8, such as an image's magic
  # number, names no method; reading it as a name raised EncodingError.
  def test_binary_string_literals
    text = <<~'RUBY'
      class Sniff
        JPEG = "\xFF\xD8\xFF".b
        def initialize
          @seen = { jpeg: false }
        end
        def jpeg?(head) = head.start_with?(JPEG)
        def other(head) = head.__send__("\xFF")
      end
    RUBY
    named = Sigfactory::CollectionFlow.named([text])
    assert_includes named, "\u{FFFD}"
    held, = Sigfactory::CollectionFlow.held_hashes([text.sub(/^  def other.*\n/, "")])
    assert_includes held, "@seen"
    assert_empty Sigfactory::CollectionFlow.reflected([text])
  end

  # instance_variable_get asks for the variable's name, so a send of a name
  # alone never is one, whatever the name.
  def test_a_send_of_a_name_alone_reads_no_variable_by_name
    any = Set[Sigfactory::CollectionFlow::ANY_VARIABLE]
    ["send(k)", "row.public_send(k)", "send(\"old_\#{k}\")", "send(k) { 1 }", "send"].each { |text| assert_empty Sigfactory::CollectionFlow.reflected([text]), text }
    ["send(k, name)", "row.public_send(k, \"@rows\")", "send(*given)", "send(k, *given)", "send(:instance_variable_get, name)", "def hand(...) = send(...)",
     "send(k, **given)"].each { |text| assert_equal any, Sigfactory::CollectionFlow.reflected([text]), text }
  end
  def test_a_result_that_cannot_carry_the_collection_keeps_its_type
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Box
          def initialize = @items = [1]
          def first = @items.first
          def counted(x)
            @items << x
            3 + 4
          end
          def through_local(x)
            copy = @items.map { _1 }
            @items << x
            copy
          end
          def through_block(x)
            @items << x
            [0].map { @items.last }
          end
          def returned(x)
            @items << x
            return @items if x
            5
          end
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      methods = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods")
      types = %w[first counted through_local through_block returned].to_h { |name| [name, methods.find { _1["owner"] == "::Box" && _1["name"] == name }&.fetch("type")] }
      kept = { "first" => nil, "counted" => "::Integer", "through_local" => nil, "through_block" => "::Array[untyped]", "returned" => nil }
      assert_equal kept, types
    end
  end

  # A block parameter that holds the changed list holds the whole def,
  # but a new literal says nothing of that list.
  def test_a_new_literal_keeps_its_type_in_a_def_that_is_held
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Cart
          def initialize
            @open = false
            @rows = {}
            @names = Hash.new { raise }
            @both = 1; @both = [2].first
            @given = Hash.new([1])
            kept = [1]
            kept << nil
            [kept].map { |k| @last = k }
          end
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      variables = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("variables").to_h { [_1["name"], _1["type"]] }

      assert_equal({ "@open" => "bool", "@rows" => "::Hash[untyped, untyped]", "@names" => "::Hash[untyped, untyped]", "@both" => nil, "@given" => "::Hash[untyped, untyped]", "@last" => nil },
                   variables.slice("@open", "@rows", "@names", "@both", "@given", "@last"))
    end
  end

  # A def that changes a collection does not hold the variables it writes
  # from values that the collection cannot reach.
  def test_a_write_apart_from_the_collection_keeps_its_type
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      FileUtils.mkdir_p(File.join(root, "sig"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "sig/cart.rbs"), "class Cart\n  def initialize: (String title, Integer first, Integer pushed) -> void\nend\n")
      File.write(File.join(root, "lib/sample.rb"), <<~'APP')
        class Cart
          def initialize(title, first, pushed)
            @title = title
            @open = false
            @first = first
            first += 1
            @pushed = pushed
            @shelf = Shelf.new(first)
            @seen = []
            @seen << pushed
            @newest = @seen.last
            @built = built
          end

          def built = [1].dup

          def fill = @built.instance_exec { push("s") }

          def add(x)
            @seen << x
          end
        end

        class Shelf
          def initialize(size) = @size = size
        end
      APP
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      variables = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("variables")
      types = %w[@title @open @first @pushed @seen @shelf @newest @built @size].to_h { |name| [name, variables.find { _1["name"] == name }&.fetch("type")] }
      kept = { "@title" => "::String", "@open" => "bool", "@first" => "::Integer", "@pushed" => "::Integer", "@seen" => "::Array[untyped]", "@shelf" => "::Shelf", "@newest" => nil, "@built" => nil, "@size" => "::Integer" }
      assert_equal kept, types
    end
  end
end
