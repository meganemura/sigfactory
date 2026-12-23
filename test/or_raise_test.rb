# frozen_string_literal: true

require "test_helper"

# `note ||= raise("none")` leaves the local with its old value, which the
# checker forgets. Where it refused the code for that, it reads a text that
# says the same with `or`.
class OrRaiseTest < Minitest::Test
  def written(text, own = [])
    Sigfactory::OrRaise.may?(text) ? Sigfactory::OrRaise.rewrite(text, reached(text), own) : text
  end

  # Each call as the checker finds it, on Ruby's own method unless a class
  # is given.
  def reached(text, owner = "::Kernel")
    text.lines.flat_map.with_index(1) do |line, at|
      line.scan(/\b(?:raise|fail|abort|exit)\b!?/).map do |name|
        Sigfactory::Parameters::Call.new(path: "a.rb", line: at, name: name, kind: "typed", receiver: nil, receiver_type: nil, reached: ["#{owner}##{name}"],
                                         arguments: [], keywords: {}, spread: nil)
      end
    end
  end

  # A library's class may have a method of the name that returns.
  def test_only_a_call_of_rubys_own_method_counts
    text = "x = a\nx ||= fail(\"no\")"
    assert_equal text, Sigfactory::OrRaise.rewrite(text, reached(text, "::Login::Strategy"), [])
    assert_equal text, Sigfactory::OrRaise.rewrite(text, reached(text) + reached(text, "::Login::Strategy"), [])
    assert_equal text, Sigfactory::OrRaise.rewrite(text, [], [])
  end

  def test_a_write_that_never_writes_is_a_test
    {
      "x = a\nx ||= raise(\"é\")\nx.up" => "x = a\nx or  raise(\"é\")\nx.up",
      "x = a\nx ||= raise Late, \"no\"" => "x = a\nx or  raise Late, \"no\"",
      "x = a\nx ||= raise if b" => "x = a\nx or  raise if b",
      "x = a\nx ||= begin\n  log\n  fail \"no\"\nend" => "x = a\nx or  begin\n  log\n  fail \"no\"\nend",
      "def a(x)\n  y = (x ||= abort(\"no\"))\nend" => "def a(x)\n  y = (x or  abort(\"no\"))\nend",
      "é = a\né ||= raise\né ||= exit!" => "é = a\né or  raise\né or  exit!"
    }.each do |text, expected|
      assert_equal expected, written(text), text
      assert_equal text.size, written(text).size
    end
  end

  def test_every_other_write_stays
    [
      "x = a\nx ||= b", "x = a\nx ||= raised(1)", "x = a\nx ||= raise_it", "x = a\nx ||= desk.raise(1)", "x = a\nx &&= raise(1)",
      # With no write before it, the name alone would be a call.
      "x ||= raise(1)",
      # `or` binds less than these.
      "x = a\ny = x ||= raise(1)", "x = a\nput(x ||= raise(1))", "def a(x) = x ||= raise(1)", "x = a\nx ||= raise(1) rescue 2", "x = a\nputs 1 if x ||= raise(1)",
      # Here a value may come.
      "x = a\nx ||= begin\n  raise\nrescue\n  1\nend", "x = a\nx ||= (raise(1) if b)",
      "@x = a\n@x ||= raise(1)", "x = a\nx ||= raise(1"
    ].each { |text| assert_equal text, written(text), text }
    assert_equal "x = a\nx ||= fail(1)\nx or  raise(1)", written("x = a\nx ||= fail(1)\nx ||= raise(1)", [:fail])
  end

  def test_the_names_a_text_gives_a_method_of_its_own
    ["def fail(x) = x", "def self.fail\nend", "define_method(:fail) { 1 }", "alias fail pass", "alias_method \"fail\", :pass", "delegate :a, :fail, to: :b"].each { |text| assert_equal [:fail], Sigfactory::OrRaise.defined_in(text), text }
    ["fail(1)", "def failed = 1", "def fail=(x)\nend", "on_error: :fail", "\"fail\""].each { |text| assert_empty Sigfactory::OrRaise.defined_in(text), text }
  end

  DESK = <<~RUBY
    class Desk
      def shown(id)
        note = Customer.find_by(id: id)&.name
        note ||= raise(ArgumentError, "no name")
        note.upcase
      end

      def owner(id)
        customer = Customer.find_by(id: id)
        customer ||= raise ActiveRecord::RecordNotFound
        customer.name.upcase
      end

      def misspelled(id)
        customer = Customer.find_by(id: id)
        customer ||= raise ActiveRecord::RecordNotFound
        customer.nmae
      end

      def shop_name(id)
        customer = Customer.find_by(id: id)
        customer ||= fail("no customer") unless id.nil?
        customer.name
      end

      def open(id)
        customer = Customer.find_by(id: id)
        customer ||= Customer.find_by(name: "Ann")
        customer.name
      end
    end
  RUBY

  # A nil that no line rules out (23 and 29), and a name the model does not have, stay
  # refused.
  def test_the_check_reads_on_with_the_old_type
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/desk.rb"), DESK)
      reported = lambda do
        _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/desk.rb")
        [out.scan(%r{^app/models/desk\.rb:(\d+)}).flatten.map(&:to_i).uniq, out + err]
      end
      found, said = reported.call
      assert_equal [17, 23, 29], found, said
      assert_includes said, "nmae"

      # A method of the app's own may return, also one with a name in pieces.
      ["class Lamp\n  def raise(*) = nil\nend\n", "class Lamp\n  def self.change = Kernel.define_method(\"ra\" + \"ise\") { |*| nil }\nend\n"].each do |text|
        File.write(File.join(dir, "app/models/lamp.rb"), text)
        found, said = reported.call
        assert_equal [5, 11, 17, 23, 29], found, "#{text}\n#{said}"
      end
    end
  end
  # What each later pass takes back or keeps, in a def of Order: a test of a
  # reader that the check reads the file again for, a rand of a range, and an
  # element of Array(value). Each speaks of the local after the write.
  LATER = {
    "a nil of the local's own call after a test" => "code = note\ncoupon.code if coupon&.percent\ncode W raise(\"none\")\ncode[0].upcase",
    "a nil handed on in a test" => "code = note\nif coupon&.percent\n  code W raise(\"none\")\n  Integer.sqrt(code.index(\"a\"))\n  coupon.code\nend",
    "right, after a test" => "code = note\nreturn unless coupon&.percent\ncode W raise(\"none\")\ncoupon.code\ncode.upcase",
    "a rand beside it" => "code = note\ncode W raise(\"none\")\nn = rand(1..6)\ncode * (n + 1)",
    "a rand beside it, a nil left" => "code = note\nn = rand(1..6)\ncode W raise(\"none\") if n + 1 > 3\ncode.upcase",
    "an element of a list" => "code = note\ncode W raise(\"none\")\nArray(instance_variable_get(:@none)).map { |one| one.size }\ncode.upcsae"
  }.freeze

  def test_each_later_pass_reads_the_same_text
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      order = File.join(dir, "app/models/order.rb")
      plain = File.read(order)
      said = ["||=", "or "].map do |write|
        defs = LATER.values.each_with_index.map { |body, i| "  def later_#{i}\n#{body.gsub(/\bW /, "#{write} ").gsub(/^/, "    ")}\n  end\n" }
        File.write(order, plain.sub(/^end\s*\z/, "\n#{defs.join}end\n"))
        _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb")
        out.lines.select { _1[/\Aapp\S+?:(\d+):/, 1].to_i > plain.lines.size }
      end
      assert_equal said.last, said.first
      assert_equal 4, said.first.size, said.first.join
    end
  end
end
