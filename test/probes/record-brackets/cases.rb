# frozen_string_literal: true

# A written signature of `new` speaks for `[]` too, as long as no text
# gives the class one of the two methods. What `Book[...]` is typed as must
# hold in each spelling that does.
BOOK = "class Book < Data\n  attr_reader title(): Integer\n  def self.new: (Integer title) -> Book\nend\n"
SHELF = "class Shelf\n  def read = Book[7]\nend\n"

case_of = ->(name, text) { [name, { "lib/probe.rb" => text + SHELF, "sig/book.rbs" => BOOK }, "Shelf.new.read", "Shelf#read"] }

CASES = [
  case_of.("brackets of a record", "Book = Data.define(:title)\n"),
  case_of.("brackets with a body of their own", "Book = Data.define(:title) do\n  def self.[](title) = title\nend\n"),
  case_of.("brackets in a later body", "Book = Data.define(:title)\nclass Book\n  class << self\n    def [](title) = title\n  end\nend\n"),
  case_of.("brackets on another name of the class", "Book = Data.define(:title)\nOther = Book\ndef Other.[](title) = title\n"),
  case_of.("brackets from a module put ahead", "module Raw\n  def [](title) = title\nend\nBook = Data.define(:title)\nBook.singleton_class.prepend(Raw)\n"),
  case_of.("brackets from a module of a class below", "module Raw\n  def [](title) = title\nend\nclass Book < Data.define(:title)\n  extend Raw\nend\n"),
  ["brackets of a record whose new is private", { "lib/probe.rb" => "Book = Data.define(:title)\nclass Book\n  private_class_method :new\nend\nclass Shelf\n  def initialize(a)\n    @one = a ? \"x\" : Book[7]\n  end\n  def read = @one\nend\n", "sig/book.rbs" => BOOK.sub("-> Book", "-> bot") }, "Shelf.new(false).read", "Shelf#read"]
]
