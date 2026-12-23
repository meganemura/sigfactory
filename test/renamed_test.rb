# frozen_string_literal: true

require "test_helper"

# Ruby's own names put back where the app gives another.
class RenamedTest < Minitest::Test
  OPEN = Sigfactory::Renamed::ANY_MIXIN

  def plain(*texts)
    files = texts.each_with_index.to_h { |text, at| ["#{at}.rb", text] }
    Sigfactory::Renamed.new(files).plain(files).values
  end

  def test_a_call_by_another_name_reads_as_the_method_it_calls
    call = "def go = Coupon.attach(Loud)\n"
    {
      "class Coupon\n  class << self\n    alias attach extend\n  end\nend\n" => "extend",
      "Coupon.singleton_class.alias_method(:attach, :prepend)\n" => "prepend",
      "Module.send(:alias_method, \"attach\", \"include\")\n" => "include",
      "class Module\n  alias mixin include\n  alias attach mixin\nend\n" => "include",
      "class Module\n  define_method(:attach, instance_method(:prepend))\nend\n" => "prepend",
      "class Coupon\n  extend Forwardable\n  def_delegator :self, :extend, :attach\nend\n" => "extend",
      "Coupon.class_eval \"alias attach extend\"\n" => "extend",
      "class Object\n  alias attach public_send\nend\n" => "public_send"
    }.each { |given, name| assert_equal call.sub("attach", name), plain(given, call).last, given }
  end

  # A computed name may reach a private method through each of these calls.
  def test_each_name_that_the_reader_of_the_callers_asks_about_is_put_back
    Sigfactory::GivenNames::HANDS.each do |name|
      ["alias go_on #{name}", "alias_method :go_on, :#{name}"].each do |given|
        assert_equal "Shelf.new.#{name}(word, 1)\n", plain("class Shelf\n  #{given}\nend\n", "Shelf.new.go_on(word, 1)\n").last, given
      end
    end
  end

  def test_the_name_is_put_back_in_a_send_and_in_a_method_object
    given = "class Module\n  alias attach extend\nend\n"
    assert_equal "# é\nCoupon.send(:extend, Loud); extend\n", plain(given, "# é\nCoupon.send(:attach, Loud); attach\n").last
    assert_equal "#{OPEN}Coupon.method(:extend).call(Loud)\n", plain(given, "Coupon.method(\"attach\").call(Loud)\n").last
  end

  def test_two_other_names_in_one_call_are_both_put_back
    given = "class Object\n  alias attach extend\n  alias relay send\nend\n"
    {
      "Coupon.relay(:attach, Loud)\n" => "Coupon.send(:extend, Loud)\n",
      "Coupon.relay(:extend, Loud)\n" => "Coupon.send(:extend, Loud)\n",
      "Coupon.send(:relay, 'attach', Loud)\n" => "Coupon.send(:send, :extend, Loud)\n",
      "Coupon.relay(NAME, Loud)\n" => "Coupon.send(NAME, Loud)\n"
    }.each { |call, read| assert_equal read, plain(given, call).last, call }
  end

  # A name outside a call that is put back may reach any call.
  def test_a_name_the_calls_do_not_show_mixes_in_any_module
    given = "class Object\n  alias attach extend\n  alias relay send\nend\n"
    ["HOW = :attach\n", "%w[attach].each { Coupon.send(_1, Loud) }\n", "[Loud].each(&:attach)\n", "Coupon.then { _1.method(:relay) }\n",
     "[Coupon, Loud].inject(:attach)\n", "eval(\"Coupon.attach(Loud)\")\n", "Coupon.go(attach: Loud)\n"].each do |call|
      assert_operator plain(given, call).last, :start_with?, OPEN, call
    end
  end

  # A name in parts or by an escape is written out, so that a reader that
  # looks for the word finds it, and each line stays where it was.
  def test_a_name_that_a_literal_hides_is_written_out
    call = "Coupon.attach(Loud)\n"
    ['alias attach :"ex\x74end"', 'alias_method :attach, "ex" "tend"', 'alias_method :attach, "ex#{"tend"}"', 'alias_method(:"at\x74ach", :extend)'].each do |given|
      assert_equal "Coupon.extend(Loud)\n", plain("class Module\n  #{given}\nend\n", call).last, given
    end
    assert_equal "Coupon.send(:extend, Loud) # é\n", plain("Coupon.send(:\"ex\\x74end\", Loud) # é\n").last
    assert_equal "Coupon.send((:extend\n), Loud)\n", plain("Coupon.send(\"ex\" \\\n  \"tend\", Loud)\n").last
    assert_equal "Coupon.send(:extend, Loud)\n", plain("class Module\n  alias attach extend\nend\n", "Coupon.send(:\"at\\x74ach\", Loud)\n").last
  end

  def test_a_prefix_of_delegate_is_a_name
    assert_equal "shelf.extend(Loud)\n", plain("delegate :extend, to: :klass, prefix: true\n", "shelf.klass_extend(Loud)\n").last
    assert_equal "shelf.extend(Loud)\n", plain("delegate :extend, to: :klass, prefix: :its\n", "shelf.its_extend(Loud)\n").last
  end

  # What the text does not spell may be any name, and a mixer kept as an
  # object may be called anywhere: any module may then be mixed in.
  def test_a_name_the_text_does_not_give_mixes_in_any_module
    [
      "class Module\n  %i[extend include].each { |name| alias_method \"my_\#{name}\", name }\nend\n",
      "class Module\n  alias_method NAME, :extend\nend\n",
      "class Module\n  alias << include\nend\n",
      "class Module\n  alias attach include\n  alias attach prepend\nend\n",
      "class Module\n  alias send extend\nend\n",
      "class Module\n  alias_method :define_method, :include\nend\n",
      "HOW = Coupon.method(:extend)\n",
      "HOW = :extend.to_proc\n",
      "delegate :extend, to: :klass, prefix: PREFIX\n",
      "Coupon.class_eval \"alias \#{name} extend\"\n"
    ].each { |text| assert_equal ["#{OPEN}#{text}"], plain(text), text }
    assert_equal 1, OPEN.lines.size
  end

  def test_what_gives_no_other_name_changes_nothing
    [
      "class Coupon\n  alias total count\n  alias_method :sum, :total\n  extend Loud\nend\n",
      "class Coupon\n  %w[total sum].each { |name| alias_method \"\#{name}_was\", name }\n  def as_json(*) = super(include: :lines)\nend\n",
      "class Coupon\n  define_method(:attach) { |on| on }\n  delegate :extend, to: :klass\n  respond_to?(:extend)\nend\n",
      "class Module\n  alias_method :attach, :class_eval\n  alias relay attach\nend\n",
      "class Module\n  alias_method :extend, :extend\n  def note = \"a\\nb\"\nend\n",
      "alias attach\n"
    ].each do |text|
      files = { "a.rb" => text, "b.rb" => "Coupon.sum(1)\nCoupon.attach(Loud)\n" }
      assert_same files, Sigfactory::Renamed.new(files).plain(files), text
    end
  end

  def test_a_mixers_name_handed_to_a_call_that_runs_it_opens_the_text
    [
      "[Coupon, Loud].reduce(:extend)\n",
      "[Loud].inject(Coupon, :extend)\n",
      "[Coupon, Loud].inject(\"extend\")\n",
      "[Coupon, Loud].send(:reduce, :extend)\n",
      "[Coupon, Loud].public_send(\"inject\", \"prepend\")\n",
      "[Coupon, Loud].reduce(\"extend\", &nil)\n",
      "[Loud].reduce(Coupon, \"extend\") { nil }\n",
      "def mix(how, &block) = [Coupon, Loud].reduce(how, &block)\n",
      "[Coupon, Loud].reduce(&:extend)\n",
      "[Coupon].each_with_object(Loud, &:extend)\n",
      "{ Coupon => Loud }.each_pair(&:include)\n",
      "[Coupon, \"include Loud\"].reduce(:class_eval)\n",
      "Coupon.try(:extend, Loud)\n",
      "Coupon.try \"extend\", Loud\n",
      "Coupon.send(:send, :extend, Loud)\n",
      "mix(:extend, Coupon, Loud)\n",
      "def mix(how) = [Coupon, Loud].reduce(how)\n",
      "[Coupon, Loud].reduce(\"ext\#{rest}\")\n",
      "how = :extend\n[Coupon, Loud].reduce(&how)\n",
      "def mix(how) = [Coupon].each_with_object(Loud, &how)\n",
      "[Coupon, Loud].method(:reduce).call(name)\n",
      "Enumerable.instance_method(\"inject\").bind_call([Coupon, Loud], name)\n",
      "alias fold reduce\n",
      "Array.alias_method(:fold, :reduce)\n",
      "how = :reduce\n[Coupon, Loud].public_send(how, name)\n",
      "name.to_sym.method(:to_proc).call.call(Coupon, Loud)\n",
      "name.to_sym.public_send(:to_proc).call(Coupon, Loud)\n",
      "def fold(&block) = [1, 2].reduce(0, &block)\n"
    ].each { |text| assert_equal ["#{OPEN}#{text}"], plain(text), text }
  end

  def test_a_name_in_parts_counts_as_well
    assert_equal ["#{OPEN}[Coupon, Loud].reduce(:extend)\n"], plain("[Coupon, Loud].reduce(:\"ext\\x65nd\")\n")
  end

  def test_a_fold_or_a_name_that_mixes_nothing_leaves_the_text_as_it_is
    [
      "[1, 2].reduce(:+)\n",
      "[1, 2].inject(0, \"+\")\n",
      "[1, 2].reduce(0) { |sum, each| sum + each }\n",
      "[1, 2].reduce(&method(:add))\n",
      "names.include?(:extend) && name == :prepend\n",
      "order.as_json(include: :lines)\n",
      "Coupon.extend(Loud)\n",
      "Coupon.send(:extend, Loud)\n",
      "[1, 2].send(:reduce, :+)\n",
      "name.to_sym.to_proc.call(Coupon)\n",
      "%w[a b].map(&:upcase)\n"
    ].each { |text| assert_equal [text], plain(text), text }
  end
end
