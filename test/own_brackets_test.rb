# frozen_string_literal: true

require "test_helper"
require "sigfactory/own_brackets"

# `Book[42]` runs what `Book.new(42)` runs, so the signature written for new
# speaks for both, until a text gives the class one of the two.
class OwnBracketsTest < Minitest::Test
  BOOK = "Book = Data.define(:title, :pages)\n"
  SIGNATURE = <<~RBS
    class Book < Data
      attr_reader title(): String
      attr_reader pages(): Integer
      def self.new: (String title, Integer pages) -> instance
                  | (title: String, pages: Integer) -> instance
    end
  RBS

  def taken(text) = Sigfactory::OwnBrackets.taken({ "lib/shelf.rb" => text })

  def test_only_a_class_of_the_texts_may_have_its_own
    assert_empty taken(BOOK)
    assert_empty taken("#{BOOK}class Shelf; def [](at) = at; end")
    assert_equal Set["Shelf"], taken("class Shelf; def self.[](at) = at; end")
    assert_equal Set["Book"], taken("class Book; class << self; alias [] build; end; end")
    assert_equal Set["Book"], taken("class Book; end\ndef Book.new(title) = super(title.to_s, 1)")
  end

  def test_a_class_with_one_below_it_counts
    assert_equal Set["Book"], taken("#{BOOK}class Novel < Book; end")
    assert_equal Set["Rows", "Book"], taken("Novel = Class.new(Rows::Book) { def initialize(title:) = super }")
    assert_equal Set["Data"], taken("class Book < Data.define(:title); end")
  end

  def test_a_text_that_may_give_any_class_one_answers_nothing
    [
      "module Finds; def [](at) = at; end",
      "Finds = Module.new { def [](at) = at }",
      "class Data; def self.[](*) = 1; end",
      "class Class; def new(*) = 1; end",
      "class Object; def self.[](*) = 1; end",
      "Book = Data.define(:title) { def self.[](title) = new(title.to_s) }",
      "Other = Book\ndef Other.new(title) = 1",
      "kind.define_singleton_method(name) { 1 }",
      "Book.instance_eval(code)",
      "Book.singleton_class.prepend(Finds)",
      "module Rows; class self::Book; def self.[](at) = at; end; end",
      "class Novel < kind; end",
      "Novel = Class.new(kind)",
      "class Finds; def [](at) = at; end\nmodule Rows; module Finds; end; end"
    ].each { assert_nil taken(_1), _1 }
  end

  def project(ruby, rbs = SIGNATURE)
    Dir.mktmpdir do |root|
      { "sample.gemspec" => "Gem::Specification.new { |s| s.name = 'sample' }", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n", "lib/sample.rb" => ruby, "sig/hand/book.rbs" => rbs }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      refute_match(/Sigfactory::|UnknownError/, out + err)
      out.lines.filter_map { _1[/\A(?:lib|sig)\S*?:(\d+):.*\[error\]/, 1]&.to_i }.uniq
    end
  end

  USES = <<~RUBY
    class Shelf
      def by_place = Book[42, 3]
      def by_name = Book[title: 42, pages: 3]
      def right = [Book["read", 3], Book[title: "read", pages: 3]]
    end
  RUBY

  def test_check_refuses_in_brackets_what_new_refuses
    assert_equal [3, 4], project(BOOK + USES)
    assert_equal [3], project("#{BOOK.sub("Data.define", "Struct.new")}#{USES}", <<~RBS)
      class Book < Struct[untyped]
        attr_accessor title(): String
        attr_accessor pages(): Integer
        def self.new: (?String title, ?Integer pages) -> instance
                    | (?title: untyped, ?pages: Integer) -> instance
      end
    RBS
  end

  # Only the types of the arguments go over. The rest of what a person says
  # of new, such as that it is private or gives a Book, is no word on [].
  def test_the_count_the_result_and_the_visibility_stay_those_of_ruby
    count = "class Shelf\n  def odd = Book[\"read\", 3, 4]\n  def right = Book[\"read\", 3].pages\nend\n"
    assert_equal [3], project(BOOK + count, SIGNATURE.sub(/ def self.new.*?(?=^end)/m, " def self.new: (*untyped, **untyped) -> instance\n"))
    hidden = SIGNATURE.sub("def self.new", "private def self.new").gsub("-> instance", "-> bot")
    assert_equal [3, 4], project(BOOK + USES, hidden)
    below = "#{BOOK}class Novel < Book\n  def initialize(title:, pages:) = super(title: title.to_s, pages:)\nend\nclass Shelf\n  def right = Novel[42, 3]\nend\n"
    assert_empty project(below) & [6]
  end

  def test_a_name_means_what_it_means_beside_new
    ruby = "module Rows\n  class Title; end\n  Book = Data.define(:title, :kind, :note)\n  def self.right = Book[Title.new, 1, nil]\n  def self.wrong = Book[1, 1, nil]\n  def self.other = Book[Title.new, 1, 2]\nend\n"
    rbs = "module Rows\n  type kind = String\n  class Book < Data\n    def self.new: (Title title, kind kind, String? note) -> instance\n  end\nend\n"
    assert_equal [5, 6], project(ruby, rbs)
  end

  def test_brackets_that_a_text_writes_keep_taking_anything
    assert_empty project("#{BOOK}#{USES}class Book\n  def self.new(*places, **names) = allocate\nend\n") & [3, 4]
    assert_empty project("#{BOOK}#{USES}module Finds\n  def [](*, **) = 1\nend\n")
  end

  def test_a_written_signature_of_brackets_is_no_false_one
    written = SIGNATURE.sub("end\n", "  def self.[]: (Integer title, Integer pages) -> instance\nend\n")
    assert_equal [4, 5], project(BOOK + USES, written)
  end
end
