# frozen_string_literal: true

# A test that puts a stub in place of a method, and a body of the app that
# calls it. A stub gives 3. Where the value named is another, the stub does
# not reach the body, and the type stays (right).
# name => [body, the test's line, what the class holds beside, value]
FORMS = {
  "own method, minitest" => ["own0", "Span0.new.stub(:own0, 3) { }", "def own0 = \"a\"", "3"],
  "own method, mocha" => ["own1", "Span1.any_instance.stubs(:own1).returns(3)", "def own1 = \"a\"", "3"],
  "own method, rspec" => ["own2", "allow_any_instance_of(Span2).to receive(:own2).and_return(3)", "def own2 = \"a\"", "3"],
  "own method of the class" => ["self.class.own3", "Span3.expects(:own3)", "def self.own3 = \"a\"", "3"],
  "a value of a library" => ["Time.current", "Time.stub(:current, 3) { }", "", "3"],
  "a value of Rails" => ["Rails.application", "Rails.stubs(:application).returns(3)", "", "3"],
  "a column" => ["Coupon.new.code", "Coupon.any_instance.stubs(:code).returns(3)", "", "3"],
  "a method of Ruby's own" => ["Date.today", "Date.stubs(:today).returns(3)", "", "3"],
  "a class under a second name" => ["self.class.own8", "Span8::STORE.stubs(:own8).returns(3)", "STORE = self\n  def self.own8 = \"a\"", "3"],
  "many at once" => ["own9", "Span9.any_instance.stubs(own9: 3)", "def own9 = \"a\"", "3"],
  "another class of the name (right)" => ["own10", "Coupon.stubs(:own10).returns(3)", "def own10 = \"a\"", "\"a\""],
  "one that is never called (right)" => ["own11", "Span11.any_instance.expects(:own11).never", "def own11 = \"a\"", "\"a\""],
  "no stub (right)" => ["own12", "Span12.new.own12", "def own12 = \"a\"", "\"a\""],
  "a length from the stubbed time" => ["1.day.ago", "Span13.new", "", "3"],
  "a value of a library with no stub (right)" => ["Time.at(0)", "Span14.new", "", "Time.at(0)"]
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.flat_map do |(body, test, beside, _), at|
    [["app/models/span#{at}.rb", "class Span#{at}\n  #{beside}\n\n  def ask\n    #{body}\n  end\nend\n"],
     ["test/models/span#{at}_test.rb", "require \"test_helper\"\n\nclass Span#{at}Test < ActiveSupport::TestCase\n  test(\"a\") { #{test} }\nend\n"]]
  end.to_h
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, _, value)), at| [name, nil, value, "Span#{at}#ask"] }.freeze
