# frozen_string_literal: true

require "test_helper"
require "json"
require "tmpdir"

# What sigfactory says of the types that someone wrote under sig/ by hand:
# `check` names the ones that leave out a nil the code gives (MissedNils), and
# `assumed` the ones that some value with no type stands behind (HandLines).
class HandLinesTest < Minitest::Test
  def test_absolute_declarations_reset_the_owner_for_claims_and_observations
    files = { "desk.rbs" => <<~RBS }
      module Outer
        module ::Office
          class Desk
            @label: String
          end
        end
        interface ::_Label
          def name: () -> String
        end
      end
    RBS
    claims = Sigfactory::HandLines.claims(files)
    assert_equal [["Office::Desk", 4], ["_Label", 8]], claims.map { [_1.owner, _1.line] }
    lines = Sigfactory::HandLines.of(files, [], [], []) { nil }
    assert_equal ["@label of Office::Desk"], lines.map(&:subject)
  end

  def test_an_omitted_optional_has_no_evidence_from_the_required_suffix
    files = { "desk.rbs" => "class Desk\n  def self.label: (String, ?Integer, String?) -> void\nend\n" }
    method = Sigfactory::Results::Result.new(path: "desk.rb", line: 2, owner: "Desk", name: "label",
                                            singleton: true, body: "nil", body_text: nil, returns: [])
    call = Sigfactory::Parameters::Call.new(path: "test/desk_test.rb", line: 3, name: "label", kind: "typed",
                                           receiver: "Desk", receiver_type: "singleton(::Desk)", reached: ["::Desk.label"],
                                           arguments: [["prefix", "String"], ["source", "untyped"]], keywords: {}, spread: nil)
    full = call.with(line: 4, arguments: call.arguments + [["nil", "nil"]])
    prefix, middle = Sigfactory::HandLines.of(files, [method], [], [call, full]) { nil }
    assert_equal 2, prefix.agree
    assert_equal ["test/desk_test.rb:4"], middle.open

    tagged = call.with(line: 5, keywords: { "tag" => "String" })
    evidence = lambda do |signature|
      draft = { "desk.rbs" => "class Desk\n  def self.label: (String, ?Integer, #{signature}) -> void\nend\n" }
      Sigfactory::HandLines.of(draft, [method], [], [call, full, tagged]) { nil }.fetch(1).open
    end
    assert_equal %w[test/desk_test.rb:4 test/desk_test.rb:5], evidence.call("Hash[Symbol, String]")
    assert_equal ["test/desk_test.rb:4"], evidence.call("String?, ?tag: String")
    assert_equal ["test/desk_test.rb:4"], evidence.call("String?, **String")
  end

  def test_a_shared_parse_keeps_spelling_and_resolves_against_only_this_report
    files = { "desk.rbs" => "class Label\nend\nclass Desk\n  def label: () -> Label\nend\n" }
    original = Sigfactory::HandLines.sources(files)
    files["nested.rbs"] = "class Desk::Label\nend\n"
    nested = Sigfactory::HandLines.sources(files)
    assert_equal ["::Desk::Label"], Sigfactory::Leaks.guard_types(nested).values
    assert_equal ["::Label"], Sigfactory::Leaks.guard_types(original).values
    assert_equal ["Label"], Sigfactory::HandLines.claims(nested).map(&:type)

    files["broken.rbs"] = "class Broken\n  def bad: () -> )\nend\n"
    broken = Sigfactory::HandLines.sources(files)
    assert_empty Sigfactory::Leaks.guard_types(broken)
    assert_equal Sigfactory::HandLines.claims(files), Sigfactory::HandLines.claims(broken)
    error = Sigfactory::HandLines.claims(broken).last
    assert_equal ["broken.rbs", 2], [error.path, error.line]
  end

  GEMSPEC = <<~RUBY
    Gem::Specification.new do |spec|
      spec.name = "desk"
      spec.version = "0.1.0"
      spec.summary = "An invented gem"
      spec.authors = ["Nobody"]
      spec.files = Dir["lib/**/*.rb"]
    end
  RUBY

  # The rows of a command over an invented gem, each as its place and what it
  # says. Both checkers have to give the same.
  def rows(command, ruby, rbs, checkers: %w[scarp steep], diagnostics: "")
    found = checkers.map do |checker|
      Dir.mktmpdir do |dir|
        { "desk.gemspec" => GEMSPEC, "lib/desk.rb" => ruby, "sig/hand/desk.rbs" => rbs,
          "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\n#{diagnostics}end\n" }.each do |path, text|
          FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
          File.write(File.join(dir, path), text)
        end
        with_checker(checker) do
          status, out, err = Shop.sigfactory(dir, command, "--json")
          assert_includes [0, 1], status, err
          out.lines.map { JSON.parse(_1) }.select { _1["path"] }.map { ["#{_1["path"]}:#{_1["line"]}:#{_1["column"]}", _1["id"], _1["message"]] }
        end
      end
    end
    assert_equal 1, found.uniq.size, "the checkers differ: #{found.inspect}"
    found.first
  end

  def with_checker(name)
    before = ENV.fetch("SIGFACTORY_CHECKER", nil)
    ENV["SIGFACTORY_CHECKER"] = name
    yield
  ensure
    ENV["SIGFACTORY_CHECKER"] = before
  end

  def nils(ruby, rbs, **) = rows("check", ruby, rbs, **).map { |place, id, message| ["#{place} #{id.delete_prefix("Sigfactory::")}", message] }

  def test_a_variable_that_the_code_gives_a_nil
    found = nils(<<~RUBY, <<~RBS)
      class Desk
        def initialize(rows)
          @first = rows.first
          @size = rows.size
        end

        def pick
          @first = [1, 2].find { _1 > 2 }
        end
      end
    RUBY
      class Desk
        @first: ::Integer
        @size: ::Integer
        def initialize: (::Array[::Integer] rows) -> void
      end
    RBS
    assert_equal [["sig/hand/desk.rbs:2:10 MissedNil",
                   "The signature says `::Integer` for @first of Desk, but it can be nil: `[1, 2].find { _1 > 2 }` gives `(Integer | nil)` at lib/desk.rb:8. Write `::Integer?`, or keep the nil out there"]], found
  end

  def test_a_default_that_is_nil
    found = nils(<<~RUBY, <<~RBS)
      class Desk
        def show(book = nil, page: nil, size: 1) = "\#{book} \#{page} \#{size}"
        def self.open(book = nil) = book.to_s
        def wide(book = nil) = book.to_s
        def any(book = nil) = book.to_s
        def named(book = nil) = book.to_s
      end
    RUBY
      type book = ::Integer?
      class Desk
        def show: (?::Integer book, ?page: ::Integer, ?size: ::Integer) -> ::String
        def self.open: (?::Integer | ::String) -> ::String
        def wide: (?::Integer? book) -> ::String
        def any: (?::Object book) -> ::String
        def named: (?book) -> ::String
      end
    RBS
    assert_equal ["sig/hand/desk.rbs:3:14 MissedNil", "sig/hand/desk.rbs:3:37 MissedNil", "sig/hand/desk.rbs:4:19 MissedNil"], found.map(&:first)
    assert_equal ["The signature says `::Integer` for book of Desk#show, but it can be nil: its default is nil at lib/desk.rb:2. Write `::Integer?`, or keep the nil out there",
                  "The signature says `::Integer` for page of Desk#show, but it can be nil: its default is nil at lib/desk.rb:2. Write `::Integer?`, or keep the nil out there",
                  "The signature says `::Integer | ::String` for book of Desk.open, but it can be nil: its default is nil at lib/desk.rb:3. Write `(::Integer | ::String | nil)`, or keep the nil out there"], found.map(&:last)
  end

  # Where a line of the method itself keeps the nil out, or the variable is one
  # of the class itself and not of its objects.
  def test_whose_variable_it_is_and_what_the_code_rules_out
    ruby = <<~RUBY
      module Shelf
        @top = nil

        def keep(rows)
          one = rows.first
          return unless one

          @top = one
        end
      end

      class Desk
        include Shelf
        class << self
          def open = @count = [1].first
        end
        def several = (@left, @right = nil, 1)
      end
    RUBY
    assert_empty nils(ruby, <<~RBS)
      module Shelf
        @top: ::Integer
        def keep: (::Array[::Integer] rows) -> void
      end
      class Desk
        @count: ::Integer
        @right: ::Integer
      end
    RBS
    assert_equal ["sig/hand/desk.rbs:2:13 MissedNil", "sig/hand/desk.rbs:6:9 MissedNil"], nils(ruby, <<~RBS).map(&:first)
      module Shelf
        self.@top: ::Integer
        def keep: (::Array[::Integer] rows) -> void
      end
      class Desk
        @left: ::Integer
      end
    RBS
  end

  # The finding names the line of the place that takes the nil, and no line
  # of another parameter, or of another class with the same names.
  def test_which_line_is_named
    found = nils(<<~RUBY, <<~RBS)
      class Desk
        def show(a = nil, b = 1) = "\#{a} \#{b}"
        def page(page: nil) = page.to_s
      end
      class Tray
        def page(page: 1) = page.to_s
      end
      class Wide < Tray
        def pick(rows) = @first = rows.find { _1 > 0 }
      end
      module Shop
        class ::Desk
          def pick(rows) = @size = rows.find { _1 > 0 }
        end
        class Desk
          def initialize = @size = 1
        end
      end
    RUBY
      class Desk
        @size: ::Integer
        def show: (::Integer a, ?::Integer b) -> ::String
        def page: (page: ::Integer) -> ::String
        def pick: (::Array[::Integer] rows) -> void
      end
      class Tray
        @first: ::Integer
        def page: (?page: ::Integer) -> ::String
      end
      class Wide < Tray
        def pick: (::Array[::Integer] rows) -> void
      end
      module Shop
        class Desk
          @size: ::Integer
        end
      end
    RBS
    assert_equal ["sig/hand/desk.rbs:2:9 MissedNil", "sig/hand/desk.rbs:8:10 MissedNil"], found.map(&:first)
  end

  # A raise or another value right behind the write leaves no nil in the
  # variable. A return leaves it there.
  def test_a_nil_that_does_not_stay
    ruby = <<~RUBY
      class Desk
        def initialize(rows)
          @one = rows.find { _1 > 0 } or raise "none"
          @two = rows.find { _1 > 0 }
          raise "none" unless @two
          @three = rows.find { _1 > 0 }
          @three ||= 1
          @four = rows.find { _1 > 0 }
          return unless @four
          @five = rows.find { _1 > 0 } or return
        end
      end
    RUBY
    rbs = "class Desk\n#{%w[one two three four five].map { "  @#{_1}: ::Integer\n" }.join}  def initialize: (::Array[::Integer] rows) -> void\nend\n"
    assert_equal ["sig/hand/desk.rbs:5:9 MissedNil", "sig/hand/desk.rbs:6:9 MissedNil"], nils(ruby, rbs).map(&:first)
  end

  # A project may ask for the checker's own word on such a write. That one is
  # no hint, and stays.
  def test_the_severity_that_a_project_sets
    found = nils(<<~RUBY, <<~RBS, diagnostics: "  configure_code_diagnostics { |hash| hash[Steep::Diagnostic::Ruby::IncompatibleAssignment] = :error }\n")
      class Desk
        def pick(rows)
          # @type var limit: ::Integer
          limit = rows.find { _1 > 0 }
          limit.succ
        end
      end
    RUBY
      class Desk
        @first: ::Integer
        def pick: (::Array[::Integer] rows) -> ::Integer
      end
    RBS
    assert_equal ["lib/desk.rb:4:4 Ruby::IncompatibleAssignment"], found.map(&:first)
  end

  # A default counts for the written type only where all of it is known.
  def test_a_default_that_holds_a_value_with_no_type_is_open
    ruby = <<~RUBY
      require "json"
      class Tray
        def size = JSON.parse("1")
      end
      class Desk
        def size = 1
        def listed(sizes = [JSON.parse("1")]) = sizes.sum
        def keyed(sizes: { a: JSON.parse("1") }) = sizes.size
        def twice(one = Tray.new.size, two = Desk.new.size) = one + two
        def known(sizes = [1, 2], by: { a: 1 }) = sizes.sum + by.size
      end
    RUBY
    rbs = <<~RBS
      class Desk
        def size: () -> ::Integer
        def listed: (?::Array[::Integer] sizes) -> untyped
        def keyed: (?sizes: ::Hash[::Symbol, ::Integer]) -> untyped
        def twice: (?::Integer one, ?::Integer two) -> untyped
        def known: (?::Array[::Integer] sizes, ?by: ::Hash[::Symbol, ::Integer]) -> untyped
      end
    RBS
    assert_equal %w[sizes sizes one two], rows("assumed", ruby, rbs).map { _1[2][/for (\w+) of/, 1] }
  end

  # The checker reads the def again without the nil of `rand`, and what it
  # hints there beside that is no refusal which would keep the first.
  def test_a_hint_keeps_no_refusal_that_another_reading_takes_away
    ruby = <<~RUBY
      class Desk
        def pick(rows) = @first = rows.find { _1 > 0 }
        def roll
          one = rand(1..6)
          [1].each { one = nil }
          rand(1..6).succ
        end
      end
    RUBY
    rbs = <<~RBS
      class Desk
        @first: ::Integer
        def pick: (::Array[::Integer] rows) -> ::Integer?
        def roll: () -> ::Integer
      end
    RBS
    assert_equal [["sig/hand/desk.rbs:2:10", "Sigfactory::MissedNil"]], rows("check", ruby, rbs).map { _1.first(2) }
  end

  # A value with no type may be a nil that nobody sees. It is no finding, and
  # `assumed` says so for the line it stands behind.
  def test_what_nobody_can_say_is_told_apart
    ruby = <<~RUBY
      require "json"
      class Desk
        def initialize(text) = @rows = JSON.parse(text)
        def sha = @rows["sha"]
        def size = 1
        def label(name) = name.to_s
        def both = label("a") + label(sha.to_s) + label(JSON.parse("1"))
        def unused(name) = name.to_s
        def rows(list) = first(list || JSON.parse("1"))
        def first(list, at = JSON.parse("0"), by: 1) = list[at + by].to_s
      end
    RUBY
    rbs = <<~RBS
      class Desk
        @rows: ::Hash[::String, untyped]
        def initialize: (::String text) -> void
        def sha: () -> ::String
        def size: () -> ::Integer
        def label: (::String name) -> ::String
        def unused: (untyped name) -> ::String
        def rows: (::Array[::Integer]? list) -> ::String
        def first: (::Array[::Integer] list, ?::Integer at, ?by: ::Integer) -> ::String
      end
    RBS
    assert_empty nils(ruby, rbs)
    assert_equal [
      ["sig/hand/desk.rbs:2:9", nil, "`::Hash[::String, untyped]` for @rows of Desk: the value has no type at lib/desk.rb:3, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:3:19", nil, "`::String` for text of Desk#initialize: the checker followed no value to it"],
      ["sig/hand/desk.rbs:4:17", nil, "`::String` for the result of Desk#sha: the value has no type at lib/desk.rb:4, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:6:14", nil, "`::String` for name of Desk#label: the value has no type at lib/desk.rb:7, 2 other places agree"],
      ["sig/hand/desk.rbs:7:32", nil, "`::String` for the result of Desk#unused: the value has no type at lib/desk.rb:8, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:8:13", nil, "`::Array[::Integer]?` for list of Desk#rows: the checker followed no value to it"],
      ["sig/hand/desk.rbs:9:14", nil, "`::Array[::Integer]` for list of Desk#first: the value has no type at lib/desk.rb:9, and no other place speaks for the type"],
      ["sig/hand/desk.rbs:9:40", nil, "`::Integer` for at of Desk#first: the value has no type at lib/desk.rb:10, and no other place speaks for the type"]
    ], rows("assumed", ruby, rbs)
  end

  # The hints of the checker are asked for this alone, and none of them is
  # printed: `limit` is no variable of a signature.
  def test_no_hint_of_the_checker_is_printed
    assert_empty nils(<<~RUBY, <<~RBS)
      class Desk
        def initialize
          @first = 1
          # @type var limit: ::Integer
          limit = [1].first
          @last = limit
        end
      end
    RUBY
      class Desk
        @first: ::Integer
      end
    RBS
  end

  # Rails refuses to save an order with no customer, so a line may leave out
  # the nil of a row that is gone. A coupon is optional.
  def test_an_association_that_rails_requires
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir)
      File.write(File.join(dir, "app/services/receipt.rb"), <<~RUBY)
        class Receipt
          def initialize(order)
            @customer = order.customer
            @coupon = order.coupon
          end

          def read(order)
            customer = order.customer
            @customer = customer
            @customer, @size = order.customer, 1
            @customer = order.id ? (order.reload_customer) : Customer.new
            @customer = order.customer.tap { _1 }
          end
        end
      RUBY
      File.write(File.join(dir, "sig/receipt.rbs"), <<~RBS)
        class Receipt
          @customer: ::Customer
          @coupon: ::Coupon
          @size: ::Integer
          def initialize: (::Order order) -> void
          def read: (::Order order) -> void
        end
      RBS
      _, out, = Shop.sigfactory(dir, "check", "--json")
      found = out.lines.map { JSON.parse(_1) }.select { _1["path"] == "sig/receipt.rbs" }
      assert_equal ["The signature says `::Coupon` for @coupon of Receipt, but it can be nil: `order.coupon` gives `(Coupon | nil)` at app/services/receipt.rb:4. Write `::Coupon?`, or keep the nil out there"], found.map { _1["message"] }

      # The shelf holds it by the line of the signature, also where the run
      # reads one file of the code alone.
      assert_equal 0, Shop.sigfactory(dir, "baseline").first
      status, out, = Shop.sigfactory(dir, "check", "--json", "--frozen", "app/services/receipt.rb")
      assert_equal [0, ""], [status, out]
    end
  end
end
