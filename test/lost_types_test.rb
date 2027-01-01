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
    assert_empty lost(typed, "class ::Desk\nend\n", texts: { "lib/desk.rb" => "class Desk\nend\n" }).first
    # A def that is still there and has no signature has no type.
    assert_equal [["::Desk", "title", nil, "::String"], ["::Desk", "title", "text", "::String"]], lost(typed, "class ::Desk\nend\n").first
    assert_empty lost("class ::Desk\n  def label: () -> ::String\nend\n", "class ::Desk\n  def title: () -> untyped\nend\n").first
    # It had no value that a caller could use, or its type still names a list.
    %w[void bot top].each { |type| assert_empty lost(typed.sub("-> ::String", "-> #{type}"), typed.sub("-> ::String", "-> untyped")).first, type }
    assert_empty lost(typed.sub("-> ::String", "-> ::Array[::String]"), typed.sub("-> ::String", "-> ::Array[untyped]")).first
    # An overload for the body alone holds no caller.
    assert_empty lost(typed, typed.sub("-> ::String", "-> ::String\n           | (untyped text) { (::for_the_body_alone) -> bot } -> untyped")).first
    # A variable that the run did not leave open, since no code names it.
    assert_empty lost("class ::Desk\n  @owner: ::String\nend\n", "class ::Desk\nend\n", texts: { "lib/desk.rb" => "class Desk\nend\n" }).first
    # A class above declares it now.
    assert_empty lost("class ::Desk < ::Shelf\n  @owner: ::String\nend\n", "class ::Shelf\n  @owner: ::String\nend\nclass ::Desk < ::Shelf\nend\n").first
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
    # With the class's own type in place, each copy is a place.
    assert_equal ["::Order::ActiveRecord_AssociationRelation", "::Order::ActiveRecord_Relation"], found.call(original + copies, original + copies.gsub("::String", "untyped")).first.map(&:owner)
    assert_equal [[], 1], found.call(original + copies, copies.gsub("::String", "untyped"), "class Order\n  def self.open: () -> untyped\nend\n").first(2)

    page = ["::Sigfactory::Views::OrdersController", "@order"]
    before = "class ::OrdersController\n  @order: ::String\nend\nclass ::Sigfactory::Views::OrdersController\n  @order: ::String\nend\n"
    gone = "class ::OrdersController\nend\n"
    assert_equal ["::OrdersController"], found.call(before, gone, untyped: Set[page, ["::OrdersController", "@order"]]).first.map(&:owner)
    assert_equal ["@order of the pages of OrdersController was `String` and is untyped"], found.call(before, before.lines.first(3).join, untyped: Set[page]).first.map { LostTypes.said(_1) }
  end

  # Two places that only share a name say nothing of each other.
  def test_a_place_is_hidden_by_its_own_original_alone
    texts = { "app/models/order.rb" => "class Order\n  def note_label = note&.strip\n\n  def self.by(note:) = note\nend\nmodule Auth\n  def self.label = 1\n\n  module HelperMethods\n    def label = 1\n  end\nend\nclass Till\n  attr_reader :title\n\n  delegate :owner, to: :order\nend\n" }
    found = lambda do |before, written = "", after: before.gsub("::String", "untyped"), **more|
      losses, accepted = LostTypes.between(before: side(texts, before), after: side(texts, after, written), generated: { "::Order" => ["note"] }, **more)
      [losses.map { [_1.owner, _1.name, _1.slot].compact.join(" ") }, accepted]
    end
    # A method of the app whose name holds a column's.
    order = "class ::Order\n  def note_label: () -> ::String\n  def note_was: () -> ::String\n  def self.by: (note: ::String) -> ::String\nend\nclass ::Order::ActiveRecord_Relation\n  def by: (note: ::String) -> ::String\n  def where: (note: ::String) -> void\nend\ninterface ::Order::_Record\n  def note: () -> ::String\nend\n"
    assert_equal [["::Order note_label", "::Order self.by", "::Order self.by note"], 1], found.call(order, "class Order\n  def note: () -> untyped\nend\n")
    # A module of the app, whatever its name is, and a line for another one.
    auth = "module ::Auth::HelperMethods\n  def label: () -> ::String\nend\n"
    ["module Auth\n  def self.label: () -> Integer\nend\n", "module Auth\n  def label: () -> untyped\nend\n", "class Desk\n  def label: () -> untyped\nend\n"].each { |line| assert_equal [["::Auth::HelperMethods label"], 0], found.call(auth, line), line }
    # The variable of pages that two controllers render.
    shared = "::Sigfactory::Shared::View1"
    page = "class #{shared}\n  @title: ::String\nend\nclass ::Desk\n  @title: ::String\nend\n"
    both = { pages: { shared => ["::Desk", "::Shelf"] }, untyped: Set[[shared, "@title"], ["::Desk", "@title"]], after: "" }
    assert_equal [["::Desk @title"], 0], found.call(page, **both)
    assert_equal [[], 1], found.call(page, "class Desk\n  @title: untyped\nend\n", **both)
    assert_equal [["#{shared} @title"], 1], found.call(page, "class Desk\n  @title: untyped\nend\n", **both, pages: { shared => ["::Shelf"] })
    # A reader that reads no variable of its name.
    till = "class ::Till\n  @owner: ::String\n  def owner: () -> ::String\n  @title: ::String\n  def title: () -> ::String\nend\n"
    assert_equal [["::Till owner"], 2], found.call(till, "class Till\n  @owner: untyped\n  @title: untyped\nend\n")
  end

  # A new line gives the one place its type back, and sigfactory goes on
  # writing the copies with none.
  def test_a_new_line_by_hand_speaks_for_the_copies
    texts = { "app/models/order.rb" => "class Order\n  def self.open = 1\nend\n", "app/models/current.rb" => "class Current\n  def greeting = 1\nend\n" }
    found = lambda do |was, now, before, after|
      LostTypes.between(before: side(texts, was, before), after: side(texts, now, after), generated: { "::Order" => ["note"], "::Gift" => ["note"] }).first.map { [_1.owner, _1.name, _1.slot].compact.join(" ") }
    end
    reader = "  def note: () -> ::String\n"
    was = "class ::Order\n#{reader}  def note_was: () -> ::String\n  def note=: (::String) -> ::String\n  def update: (?note: ::String) -> bool\nend\nclass ::Gift < ::Order\n#{reader}  def note_was: () -> ::String\nend\n"
    now = was.gsub("::String", "untyped")
    assert_equal ["::Order note"], found.call(was, now, "", "")
    own = now.sub("  def note: () -> untyped\n", "")
    ["::String", "untyped"].each { |type| assert_empty found.call(was, own, "", "class Order\n  def note: () -> #{type}\nend\n") }
    # The line was there before and says nothing of this change, so the first
    # of these methods stands for them all, until a line names one.
    hand = "class Order\n  def note: () -> ::String\nend\n"
    assert_equal ["::Order note="], found.call(was.sub(reader, ""), own, hand, hand) - ["::Gift note"]
    assert_empty found.call(was.sub(reader, ""), own, hand, hand.sub("end", "  def note=: (untyped) -> untyped\nend")) - ["::Gift note"]

    relation = "class ::Order::ActiveRecord_Relation\n  def open: () -> ::String\nend\n"
    assert_empty found.call("class ::Order\n  def self.open: () -> ::String\nend\n#{relation}", relation.sub("::String", "untyped"), "", "class Order\n  def self.open: () -> ::String\nend\n")
    current = "class ::Current < ::ActiveSupport::CurrentAttributes\n  def greeting: () -> ::String\n  def self.greeting: () -> ::String\nend\n"
    assert_equal ["::Current greeting"], found.call(current, current.gsub("::String", "untyped"), "", "")
    assert_empty found.call(current, current.gsub("::String", "untyped"), "", "class Current\n  def greeting: () -> untyped\nend\n")
  end

  # A def of the name in a block may be another object's, so it does not
  # keep a method that the change takes out.
  def test_a_def_in_a_block_is_no_method_of_the_class
    before = "module ::Tag\n  @label: ::String\n  def heading: () -> ::String\nend\n"
    block = ->(head, self_call = "") { { "lib/tag.rb" => "module Tag\n  #{head}\n    def heading = @label\n  end#{self_call}\nend\n" } }
    ["class_methods do", "included do", "has_many :lines do", "refine String do", "Row = Class.new do", "def self.build = Class.new do"].each do |head|
      assert_empty lost(before, "module ::Tag\nend\n", texts: block.call(head)).first, head
    end
    ["if ENV[\"TAG\"]", "class_eval do"].each do |head|
      assert_equal ["@label", nil], lost(before, "module ::Tag\nend\n", texts: block.call(head)).first.map { _1[2] }, head
    end
    assert_equal 1, lost("module ::Tag::ClassMethods\n  def heading: () -> ::String\nend\n", "", texts: block.call("class_methods do")).first.size
  end

  def test_a_copy_goes_with_its_method
    before = "class ::Till\n  def clerk: () -> ::String\nend\nmodule ::Till::HelperMethods\n  def clerk: () -> ::String\nend\n"
    after = "module ::Till::HelperMethods\n  def clerk: () -> untyped\nend\n"
    block = { "app/till.rb" => "class Till\n  helper do\n    def clerk = 1\n  end\nend\n" }
    assert_empty lost(before, after, texts: block).first
    assert_equal ["::Till"], lost(before, after, texts: { "app/till.rb" => "class Till\n  helper_method :clerk\n  def clerk = 1 if ENV[\"TILL\"]\nend\n" }).first.map(&:first)
  end

  # The app's own methods on a class of a library are places of the app.
  def test_a_library_class_that_the_app_opens
    texts = { "config/initializers/zone.rb" => "class Zone\n  def shop_label = 1\nend\n" }
    before = "class ::Zone\n  def parse: () -> ::String\n  def shop_label: () -> ::String\nend\n"
    losses, _, libraries = LostTypes.between(before: side(texts, before), after: side(texts, before.gsub("::String", "untyped")), library: ->(name) { name == "::Zone" })
    assert_equal [["shop_label"], ["parse"]], [losses, libraries].map { |list| list.map(&:name) }
  end

  def test_another_name_of_a_method
    texts = { "lib/desk.rb" => "class Desk\n  def title = 1\n\n  alias mark title\nend\n" }
    before = "class ::Desk\n  def title: () -> ::String\n  alias mark title\n  alias sign mark\nend\n"
    plain = before.gsub("alias mark title", "def mark: () -> ::String").gsub("alias sign mark", "def sign: () -> ::String")
    found = ->(was, now, written = "") { LostTypes.between(before: side(texts, was), after: side(texts, now, written)).first.map(&:name) }
    gone = before.gsub("::String", "untyped")
    assert_equal ["title"], found.call(before, gone)
    assert_equal %w[mark sign title], found.call(plain, gone).sort
    assert_equal %w[mark sign], found.call(before, before.gsub(/alias (\w+) \w+/) { "def #{$1}: () -> untyped" }).sort
    assert_empty found.call(before, gone, "class Desk\n  def title: () -> untyped\nend\n")
    # A column's other name, and the keywords that go with it.
    texts = { "app/models/order.rb" => "class Order\n  alias_attribute :remark, :note\nend\n" }
    order = "class ::Order\n  def note=: (::String) -> ::String\n  def note: () -> ::String\n  alias remark note\n  alias remark= note=\n  def update: (?note: ::String, ?remark: ::String) -> bool\nend\n"
    record = order.sub("  def note: () -> ::String\n  alias remark note\n", "") + "interface ::Order::_Record\n  def note: () -> ::String\n  alias remark note\nend\n"
    [order, record].each do |was|
      losses, accepted = LostTypes.between(before: side(texts, was), after: side(texts, order.gsub("::String", "untyped"), "class Order\n  def note: () -> untyped\nend\n"), generated: { "::Order" => ["note"] })
      assert_equal [[], 1], [losses, accepted]
    end
  end

  # A name means what it means where it was written.
  def test_the_printed_types_name_their_class_in_full
    written = "module Shop\n  class Row\n  end\n  class Desk\n    def mark: () -> Row\n  end\nend\n"
    texts = { "lib/desk.rb" => "module Shop\n  class Desk\n    def mark = 1\n  end\nend\n" }
    before = LostTypes::Side.new(texts:, generated: ["class ::Row\nend\n"], written: [written])
    losses, = LostTypes.between(before:, after: side(texts, "class ::Shop::Desk\n  def mark: () -> untyped\nend\n"))
    assert_equal "class ::Shop::Desk\n  def mark: () -> ::Shop::Row\nend\n", LostTypes.signature(losses, [before])
  end

  # Two files of one side that give one name still say what they say, and
  # both sides may give it.
  def test_a_name_that_two_files_give
    need = "interface ::_Need\n  def size: () -> ::Integer\nend\n"
    desk = "class ::Desk\n  def title: () -> ::String\nend\n"
    texts = { "lib/desk.rb" => DESK }
    before = LostTypes::Side.new(texts:, generated: [need, need + desk], written: [])
    after = LostTypes::Side.new(texts:, generated: [need, need + desk.sub("::String", "untyped")], written: [])
    losses, = LostTypes.between(before:, after:)
    assert_equal ["title"], losses.map(&:name)
    assert_equal desk, LostTypes.signature(losses, [before, after])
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

  # An app that runs has signatures for a class that no check reads, too.
  def test_a_class_of_the_app_that_no_check_reads
    texts = { "app/order.rb" => "class Order\n  attribute :note, Shout.new\nend\n" }
    before = "class ::Order\n  def note: () -> ::String\nend\n"
    at = "class Order\n  def note = 1\nend\n"
    found = ->(after) { LostTypes.between(before: side({}, before), after: side(texts, after), unread: { "app/order.rb" => at }).then { |losses, _, out| [losses.map { [_1.name, _1.path] }, out] } }
    assert_equal [[["note", "app/order.rb"]], []], found.call(before.sub("::String", "untyped"))
    texts["app/order.rb"] = "class Order\n  def note = 1\nend\n"
    assert_equal [[], []], found.call("class ::Order\nend\n")
    # The change moves the def there.
    at = "class Order\nend\n"
    assert_equal [[["note", "app/order.rb"]], []], found.call("class ::Order\nend\n")
    # A checked file with the name shows the place.
    texts["lib/order.rb"] = "class Order\n\n  def note = JSON.parse(\"1\")\nend\n"
    assert_equal [[["note", "lib/order.rb"]], []], found.call(before.sub("::String", "untyped"))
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
      "lib/till.rb" => ["class Till\n  def fill\n    @x = \"shop\"\n    nil\n  end\n\n  def show = @x.to_s\nend\n", "class Till\n  def fill\n    instance_variable_set(:@x, JSON.parse(\"1\"))\n    nil\n  end\n\n  def show = @x.to_s\nend\n"],
      "lib/shelf.rb" => ["class Shelf\n  def self.fill\n    @state = \"shop\"\n    nil\n  end\n\n  def self.show = @state.to_s\nend\n", "class Shelf\n  def self.fill\n    @state = \"shop\"\n    nil\n  end\n\n  def self.any(value) = instance_variable_set(\"@state\", value)\n\n  def self.show = @state.to_s\nend\n"],
      "lib/menu.rb" => ["module Out\n  class Menu注文\n    def fill\n      @name = \"shop\"\n      nil\n    end\n  end\nend\n", "module Out\n  class Menu注文\n    def fill\n      @name = JSON.parse(\"1\")\n      nil\n    end\n  end\nend\n"]
    }
    project(forms.transform_values { head + _1.first }) do |root, write|
      forms.each { |path, (_, text)| write.call(path, head + text) }
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      ["lib/point.rb:3: the result of Point#total", "the result of Point#go", "lib/spot.rb:3: the result of Spot#total", "lib/label.rb:2: the result of Object#store_label", "lib/mark.rb:5: the result of Mark#mark", "lib/sign.rb:4: the result of Sign.mark", "lib/menu.rb:2: @name of Out", "lib/till.rb:4: @x of Till", "lib/shelf.rb:4: self.@state of Shelf"].each { assert_includes out, _1 }
    end
  end

  def test_a_file_that_the_change_takes_out_of_the_check
    project("lib/store.rb" => "class Store\n  def read = Shelf.new.name\nend\n", "lib/shelf.rb" => "class Shelf\n  def name = \"shop\"\nend\n") do |root, write|
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  ignore \"lib/shelf.rb\"\n  signature \"sig\"\nend\n")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "lib/shelf.rb:2: the result of Shelf#name was `String` and is untyped"
      # The same where the file moves to a folder that no check reads.
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.call("old/shelf.rb", "class Shelf\n  def name = \"shop\"\n  def size = 2\nend\n")
      File.delete(File.join(root, "lib/shelf.rb"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "old/shelf.rb:2: the result of Shelf#name was `String` and is untyped"
    end
  end

  def test_a_steepfile_that_does_not_run_any_more
    project("lib/shelf.rb" => "class Shelf\n  def name = \"shop\"\nend\n", "steep/level.rb" => "LEVEL = 1\n", "Steepfile" => "require_relative \"steep/level\"\ntarget :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n") do |root, write|
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      File.delete(File.join(root, "steep/level.rb"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      assert_includes err, "does not run now"
    end
  end

  # A file that no check ever read had no type to lose.
  def test_a_file_that_was_never_checked
    project("lib/shelf.rb" => "class Shelf\n  def name = \"shop\"\n  def size = 1\nend\n", "bench/shelf.rb" => "class Shelf\n  def name = \"bench\"\nend\n") do |root, write|
      write.call("lib/shelf.rb", "class Shelf\n  def size = 1\nend\n")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      # The change moves the method there.
      write.call("bench/shelf.rb", "class Shelf\n  def name = \"bench\"\n  def size = 1\nend\n")
      write.call("lib/shelf.rb", "class Shelf\n  def name = \"shop\"\nend\n")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "bench/shelf.rb:3: the result of Shelf#size was `Integer` and is untyped"
      refute_includes out, "Shelf#name was"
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
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^class Order.*\n/) { "#{_1}  def note_label = note&.strip\n\n" })
      tally = File.join(dir, "app/services/tally.rb")
      File.write(tally, "class Tally\n  def size = [1, 2].size\nend\n")
      # The app opens a class of a library, and only the change stops to call
      # a method of it.
      File.write(File.join(dir, "config/initializers/zone.rb"), "class ActiveSupport::TimeZone\n  def shop_label = \"shop\"\nend\n")
      clock = File.join(dir, "app/services/clock.rb")
      File.write(clock, "class Clock\n  def at(text) = Time.zone.parse(text)\nend\n")
      code, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, code, err
      git(dir, "init", "-q")
      git(dir, "add", "-A")
      git(dir, "commit", "-qm", "base")
      File.write(tally, "class Tally\n  def size = JSON.parse(\"2\")\nend\n")
      { "order" => "note", "customer" => "email" }.each do |model, column|
        path = File.join(dir, "app/models/#{model}.rb")
        File.write(path, File.read(path).sub(/^class .*\n/) { "#{_1}  serialize :#{column}, coder: JSON\n" })
      end
      File.write(File.join(dir, "sig/open.rbs"), "class Order\n  def note: () -> untyped\nend\n")
      File.write(clock, "class Clock\n  def at(text) = text\nend\n")
      code, out, err = Shop.sigfactory(dir, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      refute_includes out, "TimeZone"
      assert_includes out, "- app/services/tally.rb:2: the result of Tally#size was `Integer` and is untyped\n"
      assert_match(/app\/models\/customer.rb:\d+: the result of Customer#email was `String\??` and is untyped/, out)
      # The line by hand accepts the column with what Rails makes of it and
      # its other name, and no method of the app's own that reads it.
      assert_includes out, "the result of Order#note_label was `String | nil` and is untyped"
      ["email_was", "note_was", "Order#note ", "remark", "Printable"].each { refute_includes out, _1 }
      assert_includes err, "1 place lost the type and is written untyped under sig/"
      assert_includes err, "places lost the type"
    end
  end
end
