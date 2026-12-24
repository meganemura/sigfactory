# frozen_string_literal: true

require_relative "test_helper"

# The key of a `find` reads as a String only where a list in its place would
# have raised before the program goes on with the value. An Array answers
# `size`, `first`, and `each`, and none of REFUSED.
class SingleFindsTest < Minitest::Test
  REFUSED = %i[title publish update user author id vote= current=].to_set

  # Each body, whose one `find` gives a record wherever its value is read.
  SINGLE = {
    "a call on the value" => "Book.find(params[:id]).title",
    "a find with no parentheses" => "book = Book.find params[:id]\nbook.title",
    "a local" => "book = Book.find(params[:id])\nbook.publish\nbook",
    "a call that may be skipped for nil" => "book = Book.find(params[:id])\nbook&.publish\nbook",
    "a call in the arguments of another" => "book = Book.find(params[:id])\nlog(1, book.title)\nbook",
    "a call in a text" => "book = Book.find(params[:id])\n\"\#{book.title} \#{book}\"",
    "both branches" => "book = Book.find(params[:id])\nif late\n  book.publish\nelse\n  book.update(1)\nend\nbook",
    "a test of the local itself" => "book = Book.find(params[:id])\nif book\n  book.publish\nend\nbook",
    "a test of nil" => "book = Book.find(params[:id])\nreturn if book.nil?\nbook.publish\nbook",
    "a way that leaves" => "book = Book.find(params[:id])\nreturn 1 unless late\nbook.publish\nbook",
    "a second write that is passed over" => "book = Book.find(params[:id]) if params[:id]\nbook ||= Book.new\nbook.update(1)\nbook",
    "a write in a test" => "if (book = Book.find(params[:id]))\n  book.publish\nend",
    "a value that nothing reads" => "book = Book.find(params[:id])\nbook.title",
    "a new value" => "book = Book.find(params[:id])\nbook = Book.new\nbook",
    "the user that the write was tested for" =>
      "book = Book.find_by(code: 1)\nbook ||= Book.find(params[:id]) if @user&.admin?\nif @user && book\n  book.vote = Vote.of(user: @user, book: book.id).first\nend\nbook",
    "a local of a block" => "each do |one|\n  book = Book.find(params[:id])\n  book.publish\n  book\nend",
    "a block that calls on it" => "book = Book.find(params[:id])\nrespond do |to|\n  to.html { book.title }\nend\nnil",
    "a rescue that does not read it" => "book = Book.find(params[:id])\nbook.publish\nbook\nrescue KeyError\n  nil",
    "a key under another name" => "Book.find(book_params[:book_id]).title",
    "a loop" => "while more?\n  book = Book.find(params[:id])\n  book.publish\nend"
  }.freeze

  # Each body, in which a list goes on as the value.
  LISTED = {
    "the value of the method" => "Book.find(params[:id])",
    "the last write" => "book = Book.find(params[:id])",
    "a local read at once" => "book = Book.find(params[:id])\nbook",
    "a call that a list answers" => "book = Book.find(params[:id])\nbook.size\nbook",
    "a call that a list answers, first" => "book = Book.find(params[:id])\nbook.first.publish\nbook.publish",
    "one branch alone" => "book = Book.find(params[:id])\nbook.publish if late\nbook",
    "a call behind a test" => "book = Book.find(params[:id])\nlate && book.publish\nbook",
    "a call behind another's nil" => "book = Book.find(params[:id])\nlog&.add(book.title)\nbook",
    "a call in a block" => "book = Book.find(params[:id])\neach { book.publish }\nbook",
    "a call in a loop" => "book = Book.find(params[:id])\nwhile more?\n  book.publish\nend\nbook",
    "a variable of the object" => "@book = Book.find(params[:id])\n@book.publish",
    "a rescue that reads it" => "book = Book.find(params[:id])\nbook.publish\nrescue NoMethodError\n  book",
    "an ensure that reads it" => "book = Book.find(params[:id])\nbook.publish\nensure\n  log(book)",
    "a rescue that goes on" => "begin\n  book = Book.find(params[:id])\n  book.publish\nrescue NoMethodError\n  nil\nend\nbook",
    "a rescue behind the call" => "book = Book.find(params[:id])\nbook.publish rescue nil\nbook",
    "a rescue around the call" => "book = Book.find(params[:id])\nbegin\n  book.publish\nrescue NoMethodError\n  nil\nend\nbook",
    "a rescue that tries again" => "book = Book.find(params[:id])\nbook.publish\nrescue NoMethodError\n  retry",
    "a block made before" => "book = nil\nread = -> { book }\nbook = Book.find(params[:id])\nbook.publish\nread.call",
    "a block that writes it" => "book = nil\neach { book = Book.find(params[:id]) }\nbook",
    "the frame" => "book = Book.find(params[:id])\nseen = binding\nbook.publish\nseen",
    "a user of another name" => "book = Book.find(params[:id]) if @user&.admin?\nif @other && book\n  book.publish\nend\nbook",
    "a user that a call may write" => "book = Book.find(params[:id]) if @user&.admin?\nleave\nif @user && book\n  book.publish\nend\nbook",
    "a user that is written" => "book = Book.find(params[:id]) if @user&.admin?\n@user = nil\nif @user && book\n  book.publish\nend\nbook",
    "a user that a test did not hold" => "book = Book.find(params[:id]) if @user || late\nif @user && book\n  book.publish\nend\nbook",
    "another local" => "book = Book.find(params[:id])\nkept = book\nbook.publish\nkept",
    "a list around it" => "book = Book.find(params[:id])\nall = [book]\nbook.publish\nall",
    "two keys" => "Book.find(params[:id], 1).title",
    "a block of find" => "Book.find(params[:id]) { 1 }.title",
    "a key that is no literal" => "Book.find(params[name]).title",
    "a key with no room" => "Book.find(params[:x]).title",
    "a plain argument" => "Book.find(id).title"
  }.freeze

  # @rbs body: String
  def read(body) = Sigfactory::SingleFinds.written("def set(more)\n#{body}\nend\n", REFUSED).delete_prefix("def set(more)\n").delete_suffix("\nend\n")

  def test_a_find_whose_list_would_raise_reads_a_string
    SINGLE.each do |name, body|
      written = read(body)
      assert_equal body.sub(/\b(\w*params)(\[:\w+\])(?=\)|\n)/) { "\"\#{#{$1}}\"".ljust($&.length) }, written, name
      assert_equal body.length, written.length, name
    end
  end

  def test_a_find_whose_list_goes_on_stays
    LISTED.each { |name, body| assert_equal body, read(body), name }
  end

  def test_a_call_that_the_caller_does_not_name_refuses_nothing
    assert_equal "Book.find(params[:id]).title", Sigfactory::SingleFinds.written("Book.find(params[:id]).title", Set[:publish])
  end

  def test_the_names_to_ask_about_are_the_calls_on_a_receiver
    assert_equal %i[[] find title].to_set, Sigfactory::SingleFinds.names("Book.find(params[:id]).title")
    assert_empty Sigfactory::SingleFinds.names("book.title")
  end
end
