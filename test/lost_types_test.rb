# frozen_string_literal: true

require "test_helper"
require "open3"

# The places that had a type before a change and have none after it, and what
# `sigfactory rbs --since REF` says of them: it fails for each one, in the
# lines of the change and far from them, and for nothing else.
class LostTypesTest < Minitest::Test
  LostTypes = Sigfactory::LostTypes

  DESK = <<~RUBY
    class Desk
      attr_reader :owner

      def initialize(owner) = @owner = owner

      def title(text, size: 1) = text
    end
  RUBY

  OPEN = Set[["::Desk", "@owner"]].freeze

  def side(texts, generated, written = "") = LostTypes::Side.new(texts:, generated: [generated], written: [written])

  def lost(before, after, texts: { "lib/desk.rb" => DESK }, written: "", **)
    losses, accepted = LostTypes.between(before: side(texts, before), after: side(texts, after, written), **)
    [losses.map { [_1.owner, _1.name, _1.slot, _1.type] }, accepted]
  end

  def test_each_kind_of_place
    before = "class ::Desk\n  @owner: ::String\n  def title: (::String text, ?size: ::Integer) -> ::String\nend\n"
    after = "class ::Desk\n  def title: (untyped text, ?size: untyped) -> untyped\nend\n"
    found, = lost(before, after, untyped: Set[["::Desk", "@owner"]])
    assert_equal [["::Desk", nil, "@owner", "::String"], ["::Desk", "title", nil, "::String"], ["::Desk", "title", "size", "::Integer"], ["::Desk", "title", "text", "::String"]], found.sort_by { _1.map(&:to_s) }
    assert_empty lost(before, before).first
    assert_empty lost(after, after).first
  end

  def test_a_reader_says_nothing_beside_its_variable
    before = "class ::Desk\n  @owner: ::String\n  def owner: () -> ::String\nend\n"
    after = "class ::Desk\n  def owner: () -> untyped\nend\n"
    assert_equal [["::Desk", nil, "@owner", "::String"]], lost(before, after, untyped: OPEN).first
    assert_equal [["::Desk", "owner", nil, "::String"]], lost(before.sub("  @owner: ::String\n", ""), after).first
  end

  def test_what_lost_nothing
    typed = "class ::Desk\n  def title: (::String text) -> ::String\nend\n"
    # The method is gone, or has another name.
    assert_empty lost(typed, "class ::Desk\nend\n").first
    assert_empty lost("class ::Desk\n  def label: () -> ::String\nend\n", "class ::Desk\n  def title: () -> untyped\nend\n").first
    # It had no value that a caller could use, or its type still names a list.
    %w[void bot top].each { |type| assert_empty lost(typed.sub("-> ::String", "-> #{type}"), typed.sub("-> ::String", "-> untyped")).first, type }
    assert_empty lost(typed.sub("-> ::String", "-> ::Array[::String]"), typed.sub("-> ::String", "-> ::Array[untyped]")).first
    # An overload for the body alone holds no caller.
    assert_empty lost(typed, typed.sub("-> ::String", "-> ::String\n           | (untyped text) { (::for_the_body_alone) -> bot } -> untyped")).first
    # A variable that the run did not leave open, since no code names it.
    assert_empty lost("class ::Desk\n  @owner: ::String\nend\n", "class ::Desk\nend\n").first
  end

  def test_a_new_name_of_a_parameter_keeps_its_place
    before = "class ::Desk\n  def title: (::String words, ::Integer count) -> ::String\nend\n"
    renamed = "class ::Desk\n  def title: (untyped text, ::Integer count) -> ::String\nend\n"
    assert_equal [["::Desk", "title", "text", "::String"]], lost(before, renamed).first
    # One in front of the others moves them, and took no type.
    added = "class ::Desk\n  def title: (untyped text, ::String words, ::Integer count) -> ::String\nend\n"
    assert_empty lost(before, added).first
    swapped = "class ::Desk\n  def title: (::Integer count, untyped words) -> ::String\nend\n"
    assert_equal [["::Desk", "title", "words", "::String"]], lost(before, swapped).first
  end

  def test_a_line_that_a_person_wrote_decides
    before = "class ::Desk\n  def title: (::String text) -> ::String\nend\n"
    after = "class ::Desk\nend\n"
    assert_equal [[], 0], lost(before, after, written: "class Desk\n  def title: (String text) -> String\nend\n")
    assert_equal [[], 2], lost(before, after, written: "class Desk\n  def title: (untyped text) -> untyped\nend\n")
    assert_equal [[], 2], lost("class ::Desk\n  @owner: ::String\n  def owner: () -> ::String\nend\n", after, untyped: OPEN, written: "class Desk\n  attr_reader owner: untyped\nend\n")
  end

  def test_names_that_a_table_or_a_macro_gives
    texts = { "app/models/order.rb" => "class Order < ApplicationRecord\n  attribute :gift\nend\n" }
    before = "class ::Order\n  def note: () -> ::String\n  def gift: () -> ::String\n  def note_was: () -> ::String\nend\n"
    found, = LostTypes.between(before: side(texts, before), after: side(texts, before.gsub("::String", "untyped")), generated: { "::Order" => ["note"] })
    assert_equal [["note", "app/models/order.rb", 1], ["gift", "app/models/order.rb", 2]], found.map { [_1.name, _1.path, _1.line] }
  end

  # The signatures decide, and a text that does not show the name costs the
  # line alone.
  def test_a_place_that_no_text_shows
    texts = { "app/models/order.rb" => "class Order < ApplicationRecord\n  send :attribute, :gift\nend\n" }
    found = lambda do |before, **more|
      LostTypes.between(before: side(texts, before), after: side(texts, before.gsub("::String?", "untyped"), more.fetch(:written, "")), generated: { "::Order" => ["note"] })
    end
    losses, _, libraries = found.call("class ::Order\n  def gift: () -> ::String?\nend\n")
    assert_equal [["::Order", "gift", "app/models/order.rb"]], losses.map { [_1.owner, _1.name, _1.path] }
    assert_empty libraries
    # A column that may be nil stands in the interface of the record.
    record = "class ::Order\n  def note=: (::String?) -> ::String?\n  def note_was: () -> ::String?\n  def assign_attributes: (?note: ::String?) -> void\nend\nclass ::Order::ActiveRecord_Relation\n  def note_in: (?note: ::String?) -> void\nend\ninterface ::Order::_Record\n  def note: () -> ::String?\nend\n"
    losses, = found.call(record)
    assert_equal ["app/models/order.rb:1: the result of Order#note was `String?` and is untyped"], losses.map { LostTypes.said(_1) }
    assert_equal "class ::Order\n  def note: () -> ::String?\nend\n", LostTypes.signature(losses, [side(texts, record)])
    losses, accepted, = found.call(record, written: "class Order\n  def note: () -> untyped\nend\n")
    assert_equal [[], 1], [losses, accepted]
    # A method of a library is no place of the app, and is said apart.
    losses, _, libraries = found.call("class ::ActiveRecord::Core\n  def inspect: () -> ::String?\nend\n")
    assert_equal [[], ["inspect"]], [losses, libraries.map(&:name)]
  end

  # sigfactory writes a model's method on its relations again, and a
  # controller's for its pages.
  def test_what_is_written_again_beside_a_class
    texts = { "app/models/order.rb" => "class Order\n  def self.open = where(open: true)\nend\n" }
    original = "class ::Order\n  def self.open: () -> ::String\nend\n"
    copies = "class ::Order::ActiveRecord_Relation\n  def open: () -> ::String\nend\nclass ::Order::ActiveRecord_AssociationRelation\n  def open: () -> ::String\nend\n"
    found = ->(before, after = before.gsub("::String", "untyped"), written = "", **more) { LostTypes.between(before: side(texts, before), after: side(texts, after, written), **more) }
    assert_equal ["::Order"], found.call(original + copies).first.map(&:owner)
    # With the class's own type in place, the copy is the place, once.
    assert_equal ["::Order::ActiveRecord_Relation"], found.call(original + copies, original + copies.gsub("::String", "untyped")).first.map(&:owner)
    assert_equal [[], 1], found.call(original + copies, copies.gsub("::String", "untyped"), "class Order\n  def self.open: () -> untyped\nend\n").first(2)

    page = ["::Sigfactory::Views::OrdersController", "@order"]
    before = "class ::OrdersController\n  @order: ::String\nend\nclass ::Sigfactory::Views::OrdersController\n  @order: ::String\nend\n"
    gone = "class ::OrdersController\nend\n"
    assert_equal ["::OrdersController"], found.call(before, gone, untyped: Set[page, ["::OrdersController", "@order"]]).first.map(&:owner)
    assert_equal ["@order of the pages of OrdersController was `String` and is untyped"], found.call(before, before.lines.first(3).join, untyped: Set[page]).first.map { LostTypes.said(_1) }
  end

  def test_the_lines_that_give_the_types_back
    before = "class ::Desk\n  @owner: ::String\n  private def title: (::String text, ?size: ::Integer) ?{ (?) -> untyped } -> ::String\nend\n"
    after = "class ::Desk\n  private def title: (untyped text, ?size: ::Integer) ?{ (?) -> untyped } -> untyped\nend\n"
    texts = { "lib/desk.rb" => DESK }
    losses, = LostTypes.between(before: side(texts, before), after: side(texts, after), untyped: OPEN)
    assert_equal "class ::Desk\n  @owner: ::String\n  private def title: (::String text, ?size: ::Integer) ?{ (?) -> untyped } -> ::String\nend\n", LostTypes.signature(losses, [side(texts, before)])
    # The class opens as the signatures open it.
    { "module ::Desk" => "", "class ::Desk[T]" => "class Desk[T]\nend\n" }.each do |head, written|
      text = LostTypes.signature(losses, [side(texts, before.sub("class ::Desk", head), written)])
      assert_equal head, text.lines.first.chomp
      RBS::Parser.parse_signature(text)
    end
    # An overload that kept its type keeps it in the line too.
    before = "class ::Desk\n  def title: (::String text) -> ::String\n           | (::Integer text) -> ::Integer\nend\n"
    losses, = LostTypes.between(before: side(texts, before), after: side(texts, before.sub("-> ::String", "-> untyped")))
    assert_includes LostTypes.signature(losses, []), "(::Integer text) -> ::Integer"
    # A name that sigfactory makes up means nothing in a file of the app's.
    losses, = LostTypes.between(before: side(texts, before.sub("::String text", "::Sigfactory::_Needs_size text")), after: side(texts, after))
    assert_nil LostTypes.signature(losses, [])
  end

  STORE = <<~RUBY
    require "json"
    class Store
      attr_reader :name

      def initialize
        @name = read
      end

      def read = "shop"

      def label = name

      def print = show(label)

      private

      def show(text) = text.size
    end
  RUBY

  # A project with its signatures committed.
  def project(files)
    Dir.mktmpdir do |root|
      write = lambda do |path, text|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, text)
      end
      write.call("store.gemspec", 'Gem::Specification.new { |s| s.name = "store"; s.version = "1"; s.summary = "s"; s.authors = ["s"]; s.files = [] }')
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.call("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      files.each { |path, text| write.call(path, text) }
      code, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, err
      git(root, "init", "-q")
      git(root, "add", "-A")
      git(root, "commit", "-qm", "base")
      yield root, write
    end
  end

  def git(root, *command)
    assert system("git", "-C", root, "-c", "user.name=Shop", "-c", "user.email=shop@example.com", "-c", "commit.gpgsign=false", *command)
  end

  def test_one_edit_takes_types_far_from_it
    project("lib/store.rb" => STORE) do |root, write|
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err

      write.call("lib/store.rb", STORE.sub('def read = "shop"', 'def read = JSON.parse("{}")'))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      edited, far = out.split("Lost their type though the change does not edit them:")
      assert_includes edited, "the result of Store#read was `String` and is untyped\n  from `JSON.parse(\"{}\")` (lib/store.rb:9), on a line of this change"
      ["@name of Store was `String | nil`", "the result of Store#label was `String | nil`"].each { assert_includes far, _1 }
      refute_includes far, "Store#name"
      assert_equal far.scan(/^- /).size, far.scan("(lib/store.rb:9), on a line of this change").size
      assert_includes err, "lost the type; to accept one"

      # The printed lines, in a file of the app's own, give the types back.
      # What the code puts there has to hold them, which the leaks ask.
      hand = out[/```rbs\n(.*?)```/m, 1]
      write.call("sig/kept.rbs", hand.lines.grep_v(/@name|label|show/).join)
      _, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      refute_includes out, "Lost their type", out + err
      assert_includes out, "new leak for the result of Store#read. Expected ::String"

      write.call("lib/store.rb", STORE.sub('def read = "shop"', "def read\n    value = JSON.parse(\"{}\")\n    ::Kernel.raise(::TypeError) unless ::String === value\n    value\n  end"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
    end
  end

  # Each def becomes one of another form, or the class does.
  def test_other_forms_of_a_class_and_a_method
    head = "require \"json\"\n"
    body = "  def total = \"shop\"\n\n  def go = total\nend\n"
    open = body.sub('"shop"', 'JSON.parse("1")')
    forms = {
      "lib/point.rb" => ["class Point\n#{body}", "Point = Struct.new(:x) do\n#{open}"],
      "lib/spot.rb" => ["class Spot\n#{body}", "Spot = Data.define(:x) do\n#{open}"],
      "lib/label.rb" => ["def store_label = \"shop\"\n", "def store_label = JSON.parse(\"1\")\n"],
      "lib/mark.rb" => ["class Mark\n  def title = JSON.parse(\"1\")\n\n  def mark = \"shop\"\nend\n", "class Mark\n  def title = JSON.parse(\"1\")\n\n  alias mark title\nend\n"],
      "lib/sign.rb" => ["class Sign\n  def self.mark = \"shop\"\nend\n", "class Sign\n  class << self\n    attr_accessor :mark\n  end\nend\n"],
      "lib/menu.rb" => ["module Out\n  class Menu注文\n    def fill\n      @name = \"shop\"\n      nil\n    end\n  end\nend\n", "module Out\n  class Menu注文\n    def fill\n      @name = JSON.parse(\"1\")\n      nil\n    end\n  end\nend\n"]
    }
    project(forms.transform_values { head + _1.first }) do |root, write|
      forms.each { |path, (_, text)| write.call(path, head + text) }
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      ["lib/point.rb:3: the result of Point#total", "the result of Point#go", "lib/spot.rb:3: the result of Spot#total", "lib/label.rb:2: the result of Object#store_label", "lib/mark.rb:5: the result of Mark#mark", "lib/sign.rb:4: the result of Sign.mark", "lib/menu.rb:2: @name of Out"].each { assert_includes out, _1 }
    end
  end

  def test_untyped_by_hand_is_accepted
    project("lib/store.rb" => "require \"json\"\nclass Store\n  def read = \"shop\"\nend\n") do |root, write|
      write.call("lib/store.rb", "require \"json\"\nclass Store\n  def read = JSON.parse(\"{}\")\nend\n")
      write.call("sig/open.rbs", "class Store\n  # Any document.\n  def read: () -> untyped\nend\n")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      assert_includes err, "1 place lost the type and is written untyped under sig/"
    end
  end

  def test_changes_that_take_no_type
    project("lib/store.rb" => STORE, "lib/open.rb" => "require \"json\"\nclass Open\n  def data = JSON.parse(\"{}\")\nend\n") do |root, write|
      # Lines move, a method goes, one gets another name, and a new one and
      # an old one have no type.
      write.call("lib/store.rb", "# A store.\n\n#{STORE.sub("def label = name", "def sign = name").sub("show(label)", "show(sign)").sub("def read = \"shop\"", "def read = \"shops\"\n\n  def any = JSON.parse(\"{}\")")}")
      write.call("lib/open.rb", "require \"json\"\nclass Open\n  def data = JSON.parse(\"[]\")\nend\n")
      _, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      refute_includes out, "Lost their type", out + err
      refute_includes err, "lost the type"
    end
  end

  def test_what_another_version_takes_stands_apart
    project("lib/store.rb" => STORE, "Gemfile.lock" => "GEM\n") do |root, write|
      # The signatures of the commit came from a version that knew more.
      file = File.join(root, "sig/sigfactory/store.rbs")
      known = File.read(file).sub(/def print: .*/, "def print: () -> ::Integer\n  def older: () -> ::Integer")
      source = STORE.sub("  def label", "  def older = JSON.parse(\"1\")\n\n  def label")
      write.call("lib/store.rb", source)
      File.write(file, known)
      git(root, "commit", "-qam", "signatures of an older version")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err

      write.call("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n")
      write.call("README.md", "Shop\n")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      assert_includes out, "The change edits Gemfile.lock and no code, so the gems or the Ruby took these types:\n\n- lib/store.rb:11: the result of Store#older was `Integer`"

      # Beside an edit of the code, the switches, or the Steepfile nothing
      # says which of the two it was.
      { "lib/store.rb" => "#{source}# Open on Sunday.\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n# As before.\n" }.each do |path, text|
        was = File.read(File.join(root, path))
        write.call(path, text)
        code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
        assert_equal 1, code, out + err
        assert_includes err, "Gemfile.lock changed beside the code, and may have taken some of these types"
        write.call(path, was)
      end
    end
  end

  # A booted app, whose models the facts hold.
  def test_a_rails_app_fails_where_a_type_is_gone
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      tally = File.join(dir, "app/services/tally.rb")
      File.write(tally, "class Tally\n  def size = [1, 2].size\nend\n")
      code, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, code, err
      git(dir, "init", "-q")
      git(dir, "add", "-A")
      git(dir, "commit", "-qm", "base")
      File.write(tally, "class Tally\n  def size = JSON.parse(\"2\")\nend\n")
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^class Order.*\n/) { "#{_1}  serialize :note, coder: JSON\n" })
      code, out, err = Shop.sigfactory(dir, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "- app/services/tally.rb:2: the result of Tally#size was `Integer` and is untyped\n"
      # A column that may be nil, whose reader is one of the record's own.
      assert_match(/app\/models\/order.rb:\d+: the result of Order#note was `String\?` and is untyped/, out)
      refute_includes out, "note_was"
      assert_includes err, "places lost the type"
    end
  end
end
