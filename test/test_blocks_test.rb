# frozen_string_literal: true

require "test_helper"

# The names that a block of a test reads and the object it runs on answers.
class TestBlocksTest < Minitest::Test
  # The place of the call is written as «name».
  def answered?(text, type, path: "a.rb")
    at = text.index("«")
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: path, line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error", id: "Ruby::NoMethod",
                                     message: "Type `#{type}` does not have method `#{text[/«(\w+)»/, 1]}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::TestBlocks.new { plain }.answered?(row)
  end

  def nested?(groups, first: "let(:order) { Order.new(percent: «percent») }")
    answered?("RSpec.describe Order do\n  it { 1 }\n  context \"a discount\" do\n    #{first}\n#{groups}\n  end\nend\n", "::Sigfactory::Specs::Group6282abL3")
  end

  TEN = "    context(\"ten\") { let(:percent) { 10 }\n it { order } }\n"

  def test_a_let_of_each_group_within
    assert nested?(TEN)
    assert nested?(TEN + TEN)
    assert nested?("    let(:other) { 1 }\n    def helper = 1\n    context(\"deep\") { #{TEN} }\n")
    assert nested?("    context(\"ten\") { def percent = 10\n it { order } }\n")
    assert nested?(TEN, first: "before(:each) { stock «percent» }")
    assert nested?(TEN, first: "subject { «percent» }")
  end

  def test_an_example_that_misses_the_name_is_a_finding
    refute nested?("")
    refute nested?("#{TEN}    it { order }\n")
    refute nested?("#{TEN}    context(\"none\") { it { order } }\n")
    refute nested?("#{TEN}    it_behaves_like \"an order\"\n")
    refute nested?("#{TEN}    [1].each { |one| context(one) { it { order } } }\n")
    refute nested?("    context(\"deep\") { it { order }\n #{TEN} }\n")
    refute nested?("    context(\"ten\") { let(:percnt) { 10 }\n it { order } }\n")
    refute nested?(TEN, first: "before(:all) { stock «percent» }")
    refute nested?(TEN, first: "it { «percent» }")
    refute nested?(TEN, first: "let(:order) { «percent»(1) }")
  end

  def example?(line, group: "RSpec.describe \"old addresses\" do", path: "a.rb")
    answered?("#{group}\n  #{line}\nend\n", "::Sigfactory::Specs::Group6282abL1", path: path)
  end

  def test_an_example_that_says_its_type
    assert example?("it(\"moves\", type: :request) { expect(«response»).to be_ok }")
    assert example?("it \"moves\", type: :request do\n    get \"/old\"\n    expect(response).to «redirect_to»(\"/new\")\n  end")
    refute example?("it(\"moves\", type: :request) { expect(«respones»).to be_ok }")
    refute example?("it(\"moves\", type: :routing) { expect(«response»).to be_ok }")
    refute example?("it(\"moves\") { expect(«response»).to be_ok }")
    refute example?("let(:other, type: :request) { «response» }")
    refute example?("it(\"moves\", type: «response») { 1 }")
  end

  def test_the_routes_that_a_group_of_the_folder_asks
    line = "it(\"names it\") { expect(«url_for»(controller: \"orders\")).to eq \"/orders\" }"
    assert example?(line, path: "spec/routing/orders_spec.rb")
    refute example?(line, path: "spec/models/order_spec.rb")
    refute example?(line, path: "spec/routing/orders_spec.rb", group: "RSpec.describe \"orders\", type: :model do")
    refute example?(line.sub("url_for", "url_fro"), path: "spec/routing/orders_spec.rb")
  end

  def module?(block: "base.setup { «stock» }", body: "def stock = 1", hook: "def self.included(base)", type: "singleton(::ShelfHelper)")
    answered?("module ShelfHelper\n  #{hook}\n    #{block}\n  end\n\n  #{body}\nend\n", type)
  end

  def test_the_set_up_of_a_module_of_the_tests
    assert module?
    assert module?(block: "base.teardown do\n      1\n      «stock»\n    end")
    refute module?(body: "def stokc = 1")
    refute module?(body: "def self.other = 1")
    refute module?(block: "«stock»")
    refute module?(block: "base.setup { run { «stock» } }")
    refute module?(block: "base.each { «stock» }")
    refute module?(hook: "def self.stocked(base)")
    refute module?(type: "singleton(::OtherHelper)")
  end
end
