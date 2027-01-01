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
    assert_empty lost(after, after, untyped: nil).first
  end

  def test_a_reader_says_nothing_beside_its_variable
    before = "class ::Desk\n  @owner: ::String\n  def owner: () -> ::String\nend\n"
    after = "class ::Desk\n  def owner: () -> untyped\nend\n"
    assert_equal [["::Desk", nil, "@owner", "::String"]], lost(before, after, untyped: nil).first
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
    # A variable that no code names any more, and one the run did not leave open.
    assert_empty lost("class ::Desk\n  @gone: ::String\nend\n", "class ::Desk\nend\n", untyped: nil).first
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
    assert_equal [[], 2], lost("class ::Desk\n  @owner: ::String\n  def owner: () -> ::String\nend\n", after, untyped: nil, written: "class Desk\n  attr_reader owner: untyped\nend\n")
  end

  def test_names_that_a_table_or_a_macro_gives
    texts = { "app/models/order.rb" => "class Order < ApplicationRecord\n  attribute :gift\nend\n" }
    before = "class ::Order\n  def note: () -> ::String\n  def gift: () -> ::String\n  def note_was: () -> ::String\nend\n"
    found, = LostTypes.between(before: side(texts, before), after: side(texts, before.gsub("::String", "untyped")), generated: { "::Order" => ["note"] })
    assert_equal [["note", "app/models/order.rb", nil], ["gift", "app/models/order.rb", 2]], found.map { [_1.name, _1.path, _1.line] }
  end

  def test_the_lines_that_give_the_types_back
    before = "class ::Desk\n  @owner: ::String\n  private def title: (::String text, ?size: ::Integer) ?{ (?) -> untyped } -> ::String\nend\n"
    after = "class ::Desk\n  private def title: (untyped text, ?size: ::Integer) ?{ (?) -> untyped } -> untyped\nend\n"
    texts = { "lib/desk.rb" => DESK }
    losses, = LostTypes.between(before: side(texts, before), after: side(texts, after), untyped: nil)
    assert_equal "class ::Desk\n  @owner: ::String\n  private def title: (::String text, ?size: ::Integer) ?{ (?) -> untyped } -> ::String\nend\n", LostTypes.signature(losses, Set.new)
    RBS::Parser.parse_signature(LostTypes.signature(losses, Set["::Desk"]))
    # A name that sigfactory makes up means nothing in a file of the app's.
    losses, = LostTypes.between(before: side(texts, before.gsub("::String text", "::Sigfactory::_Needs_size text")), after: side(texts, after), untyped: Set.new)
    assert_nil LostTypes.signature(losses, Set.new)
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
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      assert_includes out, "another version of a gem or of Ruby took these types"
      assert_includes out, "the result of Store#older was `Integer`"

      write.call("lib/store.rb", source.sub('def read = "shop"', 'def read = JSON.parse("{}")'))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      apart, own = out.split("Lost their type in the code that the change edits:")
      assert_includes apart, "Store#older"
      assert_includes own, "Store#read"
      refute_includes own, "Store#older"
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
      code, out, err = Shop.sigfactory(dir, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "- app/services/tally.rb:2: the result of Tally#size was `Integer` and is untyped\n"
      assert_includes err, "sigfactory: 1 place lost the type"
    end
  end
end
