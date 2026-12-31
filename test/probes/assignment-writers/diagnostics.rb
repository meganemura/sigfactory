# frozen_string_literal: true

# These probes check which key a refusal names. Run with diagnosis_test.rb.
# A store accessor can be made private after Rails defines it. A public
# setter can also require a second value that assign_attributes never gives.
module AssignmentWriters
  def test_an_assignment_writer_need_not_be_a_ruby_identifier
    facts = Shop.facts
    customer = facts.model("Customer")
    theme = customer.generated_methods.find { _1.name == "theme=" }
    bad = keyword("nme").with(at: [3, 32])
    %w[été 2fa two-factor display.name].each do |key|
      setter = theme.with(name: "#{key}=")
      model = customer.with(generated_methods: [setter])
      input = facts.with(models: [model])
      call = Sigfactory::Call.new("update", "::Customer", [keyword(key), bad])
      result = Sigfactory::Diagnosis.rewrite(self.class::STEEP, call, input)
      assert_equal ["nme", 3, 32], [result.name, result.line, result.column], key
      assert_equal key, Sigfactory::Diagnosis.rewrite(self.class::STEEP, call.with(method: "update_columns"), input).name
      assert_equal key, Sigfactory::Diagnosis.rewrite(self.class::STEEP, call.with(method: "where", receiver: "singleton(::Customer)"), input).name
      [setter.with(visibility: "private"), setter.with(singleton: true), setter.with(parameters: [])].each do |wrong|
        changed = facts.with(models: [model.with(generated_methods: [wrong])])
        assert_equal key, Sigfactory::Diagnosis.rewrite(self.class::STEEP, call, changed).name
      end
    end
  end

  def test_a_store_key_needs_a_public_writer_that_takes_one_value
    facts = Shop.facts
    customer = facts.model("Customer")
    theme = customer.generated_methods.find { _1.name == "theme=" }
    value = Sigfactory::Facts::Parameter.new(kind: "req", name: "value")
    [
      [],
      [theme.with(visibility: "private")],
      [theme.with(visibility: "protected")],
      [theme.with(singleton: true)],
      [theme.with(parameters: [])],
      [theme.with(parameters: [value, value.with(name: "other")])],
      [theme.with(parameters: [value, value.with(kind: "keyreq", name: "other")])]
    ].each do |writers|
      changed = customer.with(generated_methods: writers)
      input = facts.with(models: [changed])
      call = Sigfactory::Call.new(method: "update", receiver: "::Customer", arguments: [keyword("theme"), keyword("nme")])
      assert_equal "theme", Sigfactory::Diagnosis.rewrite(self.class::STEEP, call, input).name, writers.inspect
    end
  end
end
