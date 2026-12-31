# frozen_string_literal: true

require "test_helper"
require_relative "probes/root-overload/diagnostics"
require_relative "probes/rest-array/diagnostics"

# A refusal that comes only from the overload the checker took for an
# untyped argument is not reported, and every other one is. Each test runs
# with the checker the run uses, so both are held to the same lines.
class OtherOverloadsTest < Minitest::Test
  PAIR = <<~RBS
    class Pair
      def join: (String, String) -> String | (nil, String) -> nil | (String, nil) -> nil | (nil, nil) -> nil
      def mixed: (String, String) -> String | (nil, nil) -> nil
      def listed: (Integer) -> Array[Integer] | (String) -> Array[String]
    end
  RBS

  # Each def of the class with its parameters' types, and what the check
  # prints for it, without the path.
  def lines(ruby, rbs)
    source = "class Probe\n#{ruby.gsub(/^(?=.)/, "  ")}end\n"
    signature = "class Probe\n#{rbs.gsub(/^/, "  ")}end\n"
    Probe.check(source, rbs: signature + PAIR).map { |row| "#{row.line}: #{row.message}" }
  end

  def test_a_value_that_another_overload_makes_right_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def with_no_else(order, q:)
        if q
          delta = 10 - (q || 0)
          order.line_items.build(quantity: delta)
        end
      end

      def in_place(order, q:)
        order.line_items.build(quantity: 10 - (q || 0))
      end

      def one_step_on(order, q:)
        delta = 10 - q
        total = delta * 2
        order.line_items.build(quantity: total)
      end

      def either(order, q:, flag:)
        order.line_items.build(quantity: flag ? 10 - q : 3)
      end

      def records(order, ids)
        wanted = Order.find(ids)
        [[order] - wanted, wanted - [order], [order] - Order.find(ids), wanted.each { _1 }, wanted.first]
      end

      def in_a_block(order, ids)
        wanted = Order.find(ids)
        3.times { wanted.each { |one| one.note } }
      end
    RUBY
      def with_no_else: (Order order, q: untyped) -> untyped
      def in_place: (Order order, q: untyped) -> untyped
      def one_step_on: (Order order, q: untyped) -> untyped
      def either: (Order order, q: untyped, flag: bool) -> untyped
      def records: (Order order, untyped ids) -> untyped
      def in_a_block: (Order order, untyped ids) -> untyped
    RBS
  end

  # A list may be as long as the method takes, so nothing says that the call
  # passes too much. The lines that stay: the method takes nothing there,
  # its elements are of a wrong type, there is no place left for one, or the
  # argument behind the list is wrong.
  def test_a_list_that_may_fit_is_not_refused
    rows = lines(<<~RUBY, <<~RBS)
      def handed(url, *rest) = fetch(url, *rest)
      def texts(url, texts) = fetch(url, *texts)
      def before(url, texts) = fetch(*texts, 3)
      def untyped_list(url, list) = fetch(url, *list)
      def none(url, *rest) = alone(url, *rest)
      def numbers(url, numbers) = fetch(url, *numbers)
      def full(url, *rest) = fetch(url, "a", 3, *rest)
      def behind(texts) = fetch(*texts, :b)
      def misspelled(url, *rest) = fetchh(url, *rest)
      def fetch(url, way = "", limit = 1) = url
      def alone(url) = url
    RUBY
      def handed: (String url, *untyped rest) -> String
      def texts: (String url, Array[String] texts) -> String
      def before: (String url, Array[String] texts) -> String
      def untyped_list: (String url, untyped list) -> String
      def none: (String url, *untyped rest) -> String
      def numbers: (String url, Array[Integer] numbers) -> String
      def full: (String url, *untyped rest) -> String
      def behind: (Array[String] texts) -> String
      def misspelled: (String url, *untyped rest) -> String
      def fetch: (String url, ?String way, ?Integer limit) -> String
      def alone: (String url) -> String
    RBS
    assert_equal %w[6 7 8 9 10], rows.map { _1[/\d+/] }.uniq, rows.join("\n")
  end

  # `match?` takes a String in one overload and nil in another, and join
  # has an overload for each pair.
  def test_an_argument_whose_every_value_some_overload_takes_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def question(text)
        /a/.match?(text) ? 1 : 2
      end

      def both(text, other)
        Pair.new.join(text, other)
      end
    RUBY
      def question: (String? text) -> untyped
      def both: (String? text, String? other) -> untyped
    RBS
  end

  # With an untyped value the checker takes the overload that gives Integers,
  # and the other one gives Strings.
  def test_a_block_that_another_overload_of_the_receiver_gives_a_value_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def whole(ids)
        [1, *Pair.new.listed(ids).map(&:upcase)]
      end

      def named(ids)
        list = Pair.new.listed(ids)
        list.map(&:upcase)
      end

      def written(ids)
        Pair.new.listed(ids).map { |id| id.strip.downcase }
      end

      def numbered(ids)
        Pair.new.listed(ids).map { _1.upcase } + Pair.new.listed(ids).map { it.upcase }
      end
    RUBY
      def whole: (untyped ids) -> untyped
      def named: (untyped ids) -> untyped
      def written: (untyped ids) -> untyped
      def numbered: (untyped ids) -> untyped
    RBS
  end

  # A gem that adds overloads to Integer#+, as bigdecimal does, puts its own
  # first, so `sum + yield(row)` has its class. The last two give a String
  # whatever `row` is, and a class no overload made.
  def test_the_value_of_a_block_that_another_overload_makes_right_is_not_refused
    rows = lines(<<~RUBY, <<~RBS)
      def yielded = [1, 2].inject(0) { |sum, row| sum + yield(row) }
      def given(price) = [1, 2].inject(0) { |sum, row| sum + price }

      def lines(price)
        [1, 2].each_with_index.inject(0) do |sum, (row, index)|
          puts row
          sum * price
        end
      end

      def text(price) = [1, 2].inject(0) { |sum, row| (sum + price).to_s }
      def other(price) = [1, 2].inject(0) { |sum, row| BigDecimal(price) }
    RUBY
      def yielded: () { (untyped) -> untyped } -> untyped
      def given: (untyped price) -> untyped
      def lines: (untyped price) -> untyped
      def text: (untyped price) -> untyped
      def other: (untyped price) -> untyped
    RBS
    assert_equal ["12: Cannot allow block body have type `::String` because declared as type `::Integer`", "13: Cannot allow block body have type `::BigDecimal` because declared as type `::Integer`"], rows
  end

  # `Array(ids)` is, by the first overload, the empty list that nil gives.
  # WrappedLists has the checker read such a list in another form, since code
  # may have put a value in that no overload tells of.
  def test_the_elements_of_a_wrapped_list_are_left_to_another_form
    assert_equal %w[2 3], lines(<<~RUBY, <<~RBS).map { _1[/\d+/] }.uniq
      def whole(ids) = Array(ids).map(&:to_i)
      def filled(ids) = Array(ids).fill(1).map { |one| one.upcase }
    RUBY
      def whole: (untyped ids) -> untyped
      def filled: (untyped ids) -> untyped
    RBS
  end

  # Each of these fails for every value of `ids`.
  def test_a_rest_parameter_can_change_before_the_call
    bodies = RestArray::BODIES.each_with_index.map { |body, i| "def read#{i}(ids) = Pair.new.listed(ids).map { #{body} }" }
    signatures = bodies.each_index.map { |i| "def read#{i}: (untyped ids) -> untyped" }
    assert_empty lines(bodies.join("\n") + "\n", signatures.join("\n") + "\n")
  end

  def test_an_array_can_gain_a_method_before_the_call
    bodies = RestArray::OTHER_FINDINGS.each_with_index.map do |body, i|
      "def read#{i}(ids) = Pair.new.listed(ids).map { #{body.sub('; x.upcase', "\n  x.upcase")} }\n"
    end
    signatures = bodies.each_index.map { |i| "def read#{i}: (untyped ids) -> untyped\n" }
    # The first line of each def can have unrelated findings.
    found = lines(bodies.join, signatures.join)
    assert_empty found.select { _1.to_i.odd? }, found.join("\n")
  end

  def test_a_refinement_can_answer_on_the_rest_array
    rbs = "module Loud\nend\nclass Probe\n  def run: (untyped) -> untyped\nend\n"
    assert_empty Probe.check(RestArray::REFINED, rbs: rbs + PAIR)
  end

  def test_a_rest_parameter_keeps_the_array_across_overloads
    found = lines(<<~RUBY, <<~RBS)
      def packed(ids)
        Pair.new.listed(ids).map { |*items| items.upcase }
      end

      def single(ids)
        Pair.new.listed(ids).map { |item| item.upcase }
      end

      def counted(ids)
        Pair.new.listed(ids).map { |*items| items.length }
      end
    RUBY
      def packed: (untyped ids) -> untyped
      def single: (untyped ids) -> untyped
      def counted: (untyped ids) -> untyped
    RBS
    assert_equal [3], found.map { _1[/\A\d+/].to_i }, found.join("\n")
  end

  def test_a_block_that_no_overload_of_the_receiver_makes_right_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def passed(ids)
        Pair.new.listed(ids).map(&:nmae)
      end

      def written(ids)
        Pair.new.listed(ids).map { |one| one.nmae }
      end

      def one_wrong(ids)
        Pair.new.listed(ids).map { |one| [one.to_s, one.nmae] }
      end

      def typed
        [1, 2].map(&:nmae)
      end

      def misspelled(ids)
        Array(ids).mpa(&:to_i)
      end
    RUBY
      def passed: (untyped ids) -> untyped
      def written: (untyped ids) -> untyped
      def one_wrong: (untyped ids) -> untyped
      def typed: () -> untyped
      def misspelled: (untyped ids) -> untyped
    RBS
    assert_equal [3, 7, 11, 15, 19], found.map { _1[/\A\d+/].to_i }.uniq, found.join("\n")
  end

  def test_an_argument_with_a_value_that_no_overload_takes_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def number(size)
        1 + size
      end

      def one_pair(text, other)
        Pair.new.mixed(text, other)
      end

      def also_wrong(text)
        /a/.match?(text, "b")
      end
    RUBY
      def number: (Integer? size) -> untyped
      def one_pair: (String? text, String? other) -> untyped
      def also_wrong: (String? text) -> untyped
    RBS
    assert_equal [3, 7, 11], found.map { _1.to_i }.uniq, found.join("\n")
  end

  # scarp's document gives a hash in braces a type that says nothing of the
  # untyped value in it, so such a call alone has to be asked about.
  def test_an_untyped_value_of_a_hash_in_braces_chooses_too
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def picked(given)
        pick({ a: given }).upcase
      end

      def pick(hash) = hash.fetch(:a)
    RUBY
      def picked: (untyped given) -> untyped
      def pick: (Hash[Symbol, Integer] hash) -> Integer
              | (Hash[Symbol, String] hash) -> String
    RBS
  end

  # ScarpProject hands Steep a text with the defs it does not ask about
  # blanked (AskedDefs), and only the lines it finds a choice in. What is
  # dropped is what Steep drops when it reads all of every def.
  def test_what_steep_is_asked_about_drops_what_the_whole_file_does
    skip "only scarp's project asks Steep" unless Sigfactory::ScarpProject.available?

    bodies = [
      "box.at(given).upcase", "box.at(1).upcase", "box.at(given).nope", "box&.at(given)&.upcase", "box[given].upcase", "want(box.at(given))", "want(box.at(1))",
      "box.pick(\"a\" => given).upcase", "box.pick({ a: given }).upcase", "box.pick(a: 1).nope(given)", "nope(given)", "box.at(*given).upcase",
      "v = box.at(given)\n    [1].each { v.upcase }", "v = box.at(given)\n    v = box.at(v)\n    want(v)", "v = box.at(given)\n    v += box.at(given)\n    v.upcase",
      "v = flag ? box.at(given) : \"s\"\n    v.upcase", "(box.at(given) || \"s\").upcase", "v = 1\n    while flag\n      v.upcase\n      v = box.at(given)\n    end",
      "box.with(given) { _1 }.upcase", "-> { box.at(given).upcase }.call", "want(\"\#{box.at(given).upcase}\")", "return 1\n    box.at(given).upcase",
      "box.maybe(flag ? \"s\" : nil)", "v = flag ? \"s\" : nil\n    box.maybe(v)", "box.maybe(flag ? 1 : nil)", "box.maybe((flag ? \"s\" : nil), 1)", "box.maybe(flag ? \"s\" : nil) { _1 }",
      "box&.maybe(flag ? \"s\" : nil)", "box.maybe(box.named)", "box.keyed(text: flag ? \"s\" : nil)", "box.maybe({ a: flag ? \"s\" : nil })", "box.held(flag ? \"s\" : nil) { _1.upcase }"
    ]
    # Each alone in a file, and all in one, where a file asked about for
    # one call holds the others.
    files = bodies.each_with_index.to_h { |body, i| ["app/one#{i}.rb", "class Probe\n  def use(box, given, flag)\n    #{body}\n  end\nend\n"] }
    files["app/all.rb"] = "class Probe\n#{bodies.map { "  def use(box, given, flag)\n    #{_1}\n  end\n  def quiet; 1.nope; end\n" }.join}end\n"
    # Removing the opening of the heredoc makes price look like a local
    # assigned an untyped value. It is a method returning Integer.
    files["app/cart.rb"] = <<~'SOURCE'
      class Cart
        def self.note; <<~TEXT; end
          price = Cart.input
        TEXT
        Cart.add { Cart.cost(Cart.input); Cart.cost(price) }
      end
    SOURCE
    rbs = <<~RBS
      class Cart
        def self.note: () -> String
        def self.input: () -> untyped
        def self.price: () -> Integer
        def self.add: () { () -> Integer } -> Integer
        def self.cost: (Integer) -> String
                     | (String) -> Integer
      end
      class Box
        def at: (Integer) -> Integer | (String) -> String
        def []: (Integer) -> Integer | (String) -> String
        def pick: (Hash[untyped, Integer]) -> Integer | (Hash[untyped, String]) -> String
        type name = String | nil
        def maybe: (String) -> Integer | (nil) -> nil
        def named: () -> name
        def keyed: (text: String) -> Integer | (text: nil) -> nil
        def held: (String) { (String) -> untyped } -> Integer | (nil) { (String) -> untyped } -> nil
        def with: (Integer) { (Integer) -> untyped } -> Integer | (String) { (Integer) -> untyped } -> String
      end
      class Probe
        def use: (Box box, untyped given, bool flag) -> untyped
        def quiet: () -> untyped
        def want: (String) -> untyped
      end
    RBS
    Dir.mktmpdir do |dir|
      { "Steepfile" => Probe::STEEPFILE, "sig/probe.rbs" => rbs, **files }.each { |path, text| Probe.write(dir, path, text) }
      row = ->(path, (line, column, id)) { "#{path}:#{line}:#{column} #{id}" }
      whole = Sigfactory::Project.new(dir)
      reported = whole.diagnostics.map { |found, _| row.(found.path, [found.line, found.column, found.id]) }
      dropped = Sigfactory::Project.new(dir).refused_by_choice(files).flat_map { |path, rows| rows.map { row.(path, _1) } }
      assert_includes reported, "app/cart.rb:5:11 Ruby::BlockBodyTypeMismatch"
      assert_operator dropped.size, :>, 20
      # Steep's own project drops them as it reports.
      assert_empty reported & dropped
      assert_equal reported.sort, Sigfactory::ScarpProject.new(dir).diagnostics.map { |found, _| row.(found.path, [found.line, found.column, found.id]) }.sort
    end
  end

  def test_an_overload_choice_in_a_block_at_the_root_of_a_file
    skip "only scarp's project asks Steep" unless Sigfactory::ScarpProject.available?

    rbs = <<~RBS
      class Basket
        def self.keep: [A] (A) -> A
        def self.add: () { () -> Integer } -> Integer
        def self.cost: (Integer) -> String
                     | (String) -> Integer
        def self.input: () -> untyped
      end
    RBS
    Dir.mktmpdir do |dir|
      Probe.write(dir, "Steepfile", Probe::STEEPFILE)
      Probe.write(dir, "sig/probe.rbs", rbs)
      ["{ %s }", "do %s end"].each_with_index do |block, i|
        ["Basket.input", "1", '"x"'].each_with_index do |argument, j|
          body = block % "Basket.cost(#{argument})"
          Probe.write(dir, "app/choice#{i}#{j}.rb", "Basket.add #{body}\n")
        end
      end
      [Sigfactory::Project, Sigfactory::ScarpProject].each do |project|
        reports = project.new(dir).diagnostics.map { |found, _| [found.path.to_s, found.id] }
        assert_equal [["app/choice01.rb", "Ruby::BlockBodyTypeMismatch"], ["app/choice11.rb", "Ruby::BlockBodyTypeMismatch"]], reports.sort
      end

      expected = RootOverload::BODIES.each_with_index.map do |body, i|
        path = "app/guard#{i}.rb"
        Probe.write(dir, path, "Basket.add { #{body} }\n")
        [path, "Ruby::BlockBodyTypeMismatch"]
      end
      reports = Sigfactory::ScarpProject.new(dir).diagnostics(expected.map(&:first))
      assert_equal expected.sort, reports.map { |found, _| [found.path.to_s, found.id] }.sort
    end
  end

  # `find` gives one Order or an Array of them, and neither answers nmae.
  def test_a_name_that_no_overload_answers_is_refused
    assert_equal ["3: Type `::Order` does not have method `nmae`", "8: Type `::Order` does not have method `nmae`"], lines(<<~RUBY, <<~RBS)
      def misspelled(id)
        Order.find(id).nmae
      end

      def misspelled_in_a_local(id)
        order = Order.find(id)
        order.nmae
      end
    RUBY
      def misspelled: (untyped id) -> untyped
      def misspelled_in_a_local: (untyped id) -> untyped
    RBS
  end

  def test_another_argument_that_is_wrong_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def no_column(order, q:)
        order.line_items.build(quantity: 10 - q, nope: 1)
      end

      def wrong_type(order, q:)
        delta = 10 - q
        order.line_items.build(quantity: delta, sku: 1)
      end
    RUBY
      def no_column: (Order order, q: untyped) -> untyped
      def wrong_type: (Order order, q: untyped) -> untyped
    RBS
    assert_equal ["3: LineItem has no column nope. (columns: id, order_id, sku, quantity, unit_price, created_at, updated_at)", "8: LineItem.sku takes String, not Integer."], found
  end

  # An Array of orders answers `first` and `map`, but not with these arguments.
  def test_a_name_that_another_overload_answers_with_other_arguments_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids)
        wanted = Order.find(ids)
        wanted.first(1, 2)
        wanted.first("bad")
        wanted.map(1) { |one| one }
        wanted&.first("bad")
        wanted.first(*[1, 2])
        [wanted.first, wanted.first(1), wanted.map { |one| one }, wanted&.first(1)]
      end
    RUBY
      def calls: (untyped ids) -> untyped
    RBS
    assert_equal [4, 5, 6, 7, 8], found.map(&:to_i), found.join("\n")
  end

  # `map` of an Array of orders takes a block, and 42 is none. A `&value`
  # whose proc the types do not show may be wrong too, so it stays refused.
  def test_a_block_that_another_overload_does_not_take_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids, name, one, two)
        wanted = Order.find(ids)
        wanted.map(&42)
        wanted.each(&"x")
        wanted.each_with_index(&true)
        wanted.map(&:nmae)
        wanted.each_with_index(&:id)
        wanted.map(&name)
        wanted.map(&two)
        wanted.map(&method(:text_of))
        wanted.map(&method(:nmae))
        wanted.first(&one)
        wanted.map(&42)&.first
        wanted.fetch("bad") { 3 }
        wanted.fetch_values("bad") { 3 }
        wanted.fetch(name) { 3 }
        wanted.each_slice("bad") { |some| some }
      end
    RUBY
      def calls: (untyped ids, Symbol name, ^(Order) -> String one, ^(Order, Integer) -> String two) -> untyped
      def text_of: (String) -> String
    RBS
    assert_equal [*4..18], found.map(&:to_i).uniq, found.join("\n")
  end

  def test_a_block_that_another_overload_takes_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def calls(ids, one, any, &block)
        wanted = Order.find(ids)
        wanted.map(&:id)
        wanted.map(&one)
        wanted.map(&any)
        wanted.map(&nil)
        wanted.map(&->(order) { order })
        wanted.map(&method(:text_of))
        wanted.each(&block)
        wanted.each_with_index { |order, index| [order, index] }
        wanted.fetch(0) { 3 }
        wanted.fetch_values(0, 1) { 3 }
        wanted.each_slice(2) { |some| some }
        wanted.each_with_object([]) { |order, all| all << order }
      end
    RUBY
      def calls: (untyped ids, ^(Order) -> String one, untyped any) { (Order) -> void } -> untyped
      def text_of: (Order) -> String
    RBS
  end

  # Each order of the array lacks `nmae`, whichever way the block names it.
  def test_a_wrong_call_on_what_a_block_is_given_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids)
        wanted = Order.find(ids)
        wanted.map { |one| one.nmae }
        wanted.map { _1.nmae }
        wanted.map { it.nmae }
        wanted.each { |one| one.note.to_s if one.nmae }
        wanted.each_with_index { |one, index| [one.id, index.nmae] }
        wanted.each { |one| 3.times { one.nmae } }
        wanted.each { |one| one.tap { |same| same.nmae } }
        wanted.each { |one| [defined?(one.nmae), one.nmae] }
        wanted.each { |one| one.nmae, other = 1, 2 }
        wanted.each { |one| one.update(1, 2, 3) }
        wanted.each do |one|
          one.note
          one&.nmae
        end
      end
    RUBY
      def calls: (untyped ids) -> untyped
    RBS
    assert_equal [*4..14], found.map(&:to_i).uniq, found.join("\n")
  end

  # What the types do not settle keeps no refusal: the name is another
  # value, the body asks what it is, or the block takes the value apart.
  def test_a_block_whose_calls_may_be_right_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def calls(ids, text)
        wanted = Order.find(ids)
        wanted.each { |one| one.note }
        wanted.each { |one| one.update(note: text) }
        wanted.each { |one| one.update(note: "a", customer: one.customer) }
        wanted.each { |one| one.line_items.each { |item| item.quantity } }
        wanted.each { |one| one.note = text }
        wanted.each { |one| one = one.note; one.upcase }
        wanted.each { |one| one.nmae if one.respond_to?(:nmae) }
        wanted.each { |one| defined?(one.nmae) }
        wanted.each { |one| defined?(one.nmae.other(one.nmae)) }
        wanted.each { |one| one.nmae if defined?(one.nmae) }
        wanted.each { |one| one.note, other = text, 2 }
        wanted.each { |one| one.note, *one.customer = text, 2 }
        wanted.each { |one| one.note ||= text }
        wanted.each { |one| ["a"].each { |one| one.upcase } }
        wanted.each_slice(2) { |one, two| [one.note, two.note] }
        wanted.each_with_index { |one, index| one.note if index + 1 > 2 }
        wanted.each_with_object({}) { |one, all| all[one.id] = one }
        wanted.sort_by { |one| [one.id, one.note.to_s] }
        wanted.sum { |one| one.id }
        wanted.fetch(0) { |index| index + 1 }
      end
    RUBY
      def calls: (untyped ids, untyped text) -> untyped
    RBS
  end

  # `pair` takes one Order and an Array of them. No choice makes one value
  # both, however the code hands it on.
  def test_a_value_read_twice_is_one_value
    found = lines(<<~RUBY, <<~RBS)
      def twice(ids)
        wanted = Order.find(ids)
        copy = wanted
        pair(wanted, wanted)
        pair(wanted, copy)
        pair(copy, wanted)
        pair(same(wanted), wanted)
        pair((wanted if ids) || wanted, wanted)
        [wanted].each { |one| pair(one, wanted) }
        [wanted].each { pair(_1, wanted) }
      end

      def unpacked(ids)
        wanted = Order.find(ids)
        one, two = wanted, 1
        pair(one, wanted) if two
      end

      def same_call(ids)
        pair(Order.find(ids), Order.find(ids))
      end

      def same_argument(ids)
        copy = ids
        pair(Order.find(ids), Order.find(copy))
      end

      def two_types_of_one(order, q:)
        order.line_items.build(quantity: 10 - q, sku: decimal(q))
      end
    RUBY
      def twice: (untyped ids) -> untyped
      def unpacked: (untyped ids) -> untyped
      def same_call: (untyped ids) -> untyped
      def same_argument: (untyped ids) -> untyped
      def two_types_of_one: (Order order, q: untyped) -> untyped
      def pair: (Order, Array[Order]) -> void
      def same: [T] (T) -> T
      def decimal: (BigDecimal) -> String
    RBS
    assert_equal [5, 6, 7, 8, 9, 10, 11, 17, 21, 26, 30], found.map(&:to_i), found.join("\n")
  end

  def test_a_value_read_twice_is_not_refused_where_one_choice_is_right
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def two_columns(order, q:)
        order.line_items.build(quantity: 10 - q, order_id: 5 - q)
      end

      def with_its_text(order, q:)
        delta = 10 - q
        order.line_items.build(quantity: delta, sku: delta.to_s)
        order.line_items.build(quantity: delta, sku: "\#{delta}")
        order.line_items.build(quantity: delta, sku: order.note || q.to_s)
      end

      def with_itself(ids)
        wanted = Order.find(ids)
        wanted - wanted
      end

      def two_values(order, one, many)
        found = Order.find(many)
        pair(order, found)
        pair(Order.find(one), found)
        pair(found.first || order, found)
      end
    RUBY
      def two_columns: (Order order, q: untyped) -> untyped
      def with_its_text: (Order order, q: untyped) -> untyped
      def with_itself: (untyped ids) -> untyped
      def two_values: (Order order, untyped one, untyped many) -> untyped
      def pair: (Order, Array[Order]) -> void
    RBS
  end

  # A type that no untyped argument chose, a local written again, a branch
  # that chose nothing, a block's parameter of the local's name, and a
  # parameter written on one way only.
  def test_a_value_that_no_choice_made_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def typed(order)
        [order] - Order.find(1)
      end

      def written_again(order, ids)
        wanted = Order.find(ids)
        wanted.each { _1 }
        wanted = 1
        [order] - wanted
      end

      def one_branch(order, ids, flag)
        wanted = flag ? Order.find(ids) : Order.new
        [order] - wanted
      end

      def block_parameter(order, ids)
        wanted = Order.find(ids)
        [order].each { |wanted| wanted.each { _1 } }
        wanted
      end

      def parameter(order, ids, flag)
        order = Order.find(ids) if flag
        order.each { _1 }
      end
    RUBY
      def typed: (Order order) -> untyped
      def written_again: (Order order, untyped ids) -> untyped
      def one_branch: (Order order, untyped ids, bool flag) -> untyped
      def block_parameter: (Order order, untyped ids) -> untyped
      def parameter: (Order order, untyped ids, bool flag) -> untyped
    RBS
    assert_equal [3, 10, 15, 20, 26], found.map { _1.to_i }.uniq, found.join("\n")
  end
end
