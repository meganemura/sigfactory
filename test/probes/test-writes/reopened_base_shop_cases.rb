# frozen_string_literal: true

# A file of the tests opens Rails' test class again, and what its `setup`
# writes is on each test below it. In the form of bin/probe.
FORMS = {
  "a class below another (right)" => ["class OtherA < ActiveSupport::TestCase\n  setup { @one_a = \"s\" }\nend\n", "nil"],
  "a setup" => ["class ActiveSupport::TestCase\n  setup { @one_b = \"s\" }\nend\n", '"s"'],
  "a setup in its module" => ["module ActiveSupport\n  class TestCase\n    setup { @one_c = \"s\" }\n  end\nend\n", '"s"'],
  "a setup inside another module" => ["module Shop\n  class ActiveSupport::TestCase\n    setup { @one_d = \"s\" }\n  end\nend\n", '"s"'],
  "a setup called on it" => ["ActiveSupport::TestCase.setup { @one_e = \"s\" }\n", '"s"'],
  "a hook of its load" => ["ActiveSupport.on_load(:active_support_test_case) { setup { @one_f = \"s\" } }\n", '"s"'],
  "a module that it includes" => ["module Sets\n  def before_setup = @one_g = \"s\"\nend\nclass ActiveSupport::TestCase\n  include Sets\nend\n", '"s"'],
  "a def" => ["class ActiveSupport::TestCase\n  def setup = @one_h = \"s\"\nend\n", '"s"'],
  "a def in class_eval" => ["ActiveSupport::TestCase.class_eval do\n  def setup = @one_i = \"s\"\nend\n", '"s"']
}.freeze
names = ("a".."z").first(FORMS.size)
SHOP = { "config" => ["Sigfactory.check_tests = true"], "write" => names.zip(FORMS.values).flat_map do |name, (base, _)|
  [["test/support/base_#{name}.rb", base],
    ["test/models/kept_#{name}_test.rb", "require \"test_helper\"\nrequire \"support/base_#{name}\"\nclass Kept#{name.upcase}Test < ActiveSupport::TestCase\n  test(\"any\") { @one_#{name} = 1 }\n  def one = @one_#{name}\nend\n"]]
end.to_h }.freeze
CASES = names.zip(FORMS).map { |name, (form, (_, value))| [form, nil, value, "Kept#{name.upcase}Test#one"] }.freeze
