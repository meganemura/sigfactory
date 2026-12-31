# frozen_string_literal: true

# These probes check which key a refusal names. Run with diagnosis_test.rb.
# A store accessor can be made private after Rails defines it. A public
# setter can also require a second value that assign_attributes never gives.
module AssignmentWriters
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
