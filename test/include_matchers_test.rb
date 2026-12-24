# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/renamed"
require "sigfactory/placed"

# RSpec's matcher `include` has the name of the call that mixes a module in.
# Ruby is the judge: with a class as self, where `include` is Ruby's own, no
# line of MATCHES mixes a module in, and each of MIXES does.
class IncludeMatchersTest < Minitest::Test
  # item is a module, in the worst case.
  MATCHES = <<~'RUBY'
    expect(1).to include(item)
    expect(1).not_to include(item, "a")
    expect(1).to(include(item).and(include("a")))
    expect(1).to match([include(item)])
    expect(1).to match(rows: include(item))
    expect { 1 }.to change(1).to(include(item))
    is_expected.to include(item)
    expect(1).to receive(:go).with(include(item))
  RUBY

  MIXES = <<~'RUBY'
    include(item)
    [1].each { include(item) }
    puts include(item)
    tap { |each| each.include(item) }
    (expect(1) rescue 1).then { include(item) }
    include(item).then { expect(1).to eq(1) }
  RUBY

  def plain(line, *others, path: "spec/a_spec.rb")
    files = { path => "def go(item)\n  #{line}\nend\n", **others.each_with_index.to_h { |other, at| ["#{at}.rb", other] } }
    Sigfactory::Renamed.new(files).plain(files).fetch(path).lines[1].strip
  end

  def test_the_matcher_reads_as_another_word
    MATCHES.lines(chomp: true).each { |line| assert_equal line.gsub("include(", "includ_("), plain(line) }
    MIXES.lines(chomp: true).each { |line| assert_equal line, plain(line) }
  end

  def test_ruby_mixes_nothing_in_by_a_line_that_reads_so
    { MATCHES => false, MIXES => true }.each do |lines, mixes|
      lines.lines(chomp: true).each do |line|
        made = []
        item = Module.new { define_singleton_method(:included) { |base| made << base } }
        home = Class.new
        home.define_singleton_method(:puts) { |*| nil }
        begin
          home.singleton_class.class_eval("def go(item)\n  #{line}\nend", __FILE__, __LINE__)
          home.go(item)
        rescue NameError
          nil
        end
        assert_equal mixes, made.any?, line
      end
    end
  end

  # An expectation's block may run on a class, as in Class.new { }.
  def test_a_block_in_an_expectation_keeps_the_call
    ["expect(Class.new { include(item) }).to eq(1)", "expect(1).to eq(Class.new { include(item) })", "expect(1).to satisfy { include(item) }",
     "expect(1).to eq(-> { include(item) })"].each { |line| assert_equal line, plain(line) }
  end

  # Where a class may answer `expect`, Ruby goes on to its own include.
  def test_a_word_that_the_app_may_define_keeps_the_call
    line = "expect(1).to include(item)"
    refute_equal line, plain(line)
    ["RSpec.configure { |config| config.expect_with(:rspec) { |c| c.syntax = :expect } }\n", "c.syntax = [:should, :expect]\n", "c.syntax = %i[expect should]\n",
     "RSpec.configure { |config| config.include Helpers, type: :request }\n"].each { |other| refute_equal line, plain(line, other), other }
    ["def expect(*) = self\n", "def self.is_expected = self\n", "define_method(:expect) { |*| self }\n", "alias expect itself\n", "define_method(\"is_expected\") { self }\n",
     "Object.include(RSpec::Matchers)\n", "include RSpec::Matchers\n", "class Order\n  extend ::RSpec::Matchers\nend\n"].each { |other| assert_equal line, plain(line, other), other }
    assert_equal line, plain(line, path: "app/models/order.rb")
  end

  # A reader finds a call of the checker by its line and its name.
  def test_a_call_of_the_checker_gets_the_name_that_the_text_has
    text = "expect(1).to include(a)\ninclude(a)\nexpect(1).to include(a); include(a)\nexpect(1)\n  .to include(a)\n"
    path = "spec/a_spec.rb"
    renamed = Sigfactory::Renamed.new({ path => text })
    assert_equal %w[includ_ include include include includ_], renamed.plain({ path => text }).fetch(path).scan(/includ./)
    call = Sigfactory::Parameters::Call.new(path:, line: 1, name: "include", kind: "typed", receiver: nil, receiver_type: "self", reached: [], arguments: [], keywords: {}, spread: nil, placed: nil, gives: nil)
    names = renamed.called([call, *[2, 3, 5].map { call.with(line: _1) }, call.with(name: "to"), call.with(path: "spec/b_spec.rb")]).map(&:name)
    assert_equal %w[includ_ include include includ_ to include], names
    assert_equal text, renamed.plain({ path => text }, lists: false).fetch(path)
  end

  def test_no_place_moves
    text = "def go(item)\n  # é\n  é = [\"é\"]; expect(é).to include(\"é\"); é\nend\n"
    read = Sigfactory::Renamed.new({ "spec/a_spec.rb" => text }).plain({ "spec/a_spec.rb" => text }).fetch("spec/a_spec.rb")
    assert_equal text.sub("include", "includ_"), read
    assert_equal text.encoding, read.encoding
  end

  # What it is for: no module of the app may be mixed in anywhere, and a def
  # of the app keeps its place.
  def test_a_spec_opens_no_module_of_the_app
    box = "class Box\n  def x = 1\nend\n"
    read = lambda do |text|
      files = { "box.rb" => box, "spec/a_spec.rb" => text }
      plain = Sigfactory::Renamed.new(files).plain(files)
      [plain.values.flat_map { Sigfactory::Outline.dynamic_mixins(_1).map(&:first) }, Sigfactory::Redefined.places(plain).key?(["box.rb", 2])]
    end
    assert_equal [[], false], read.("RSpec.describe Box do\n  it { expect(subject.x).to include(story.title) }\nend\n")
    assert_equal [["Late"], false], read.("RSpec.configure { |config| config.include(Late, type: :request) }\n")
    assert_equal [[nil], false], read.("RSpec.configure { |config| config.include(late, type: :request) }\n")
    assert_equal [[nil], true], read.("RSpec.configure { |config| config.prepend(late) }\n")
    assert_equal [[], false], read.("def go(name) = name.prepend(\"the \")\n")
  end
end
