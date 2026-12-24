# frozen_string_literal: true

# Ways to the Hash that holds the attributes of a class of
# ActiveSupport::CurrentAttributes: what runs on its one instance, and what
# `reset` gives back. In the form of bin/probe.
FORMS = {
  "a callback that writes nothing (right)" => ["Now.after_reset { 1 }", "", "", "1"],
  "a callback from outside" => ["Now.after_reset { @attributes[:shopper] = Odd.new }\n    Now.reset", "", "", ":odd"],
  "a def named as a hook of the tests" => ["setup.store(:shopper, Odd.new)", "", "def setup\n    Now.reset\n  end", ":odd"],
  "a block method named as a hook" => ["before { Now.reset }.store(:shopper, Odd.new)", "", "def before = yield", ":odd"],
  "a delegate to reset" => ["Now.store(:shopper, Odd.new)", "delegate :store, to: :reset", "", ":odd"],
  "the variables of the instance" => ["Now.held.store(:shopper, Odd.new)", "def held = instance_values[\"attributes\"]", "", ":odd"]
}.freeze
names = ("a".."z").first(FORMS.size)
SHOP = { "write" => { "app/models/odd.rb" => "class Odd\n#{names.map { |name| "  def badge_#{name} = :odd\n" }.join}end\n" }.merge(names.zip(FORMS.values).flat_map do |name, (serve, own, desk, _)|
  fill = ->(text) { text.gsub(/\bNow\b/, "Now#{name}") }
  [["app/models/buyer#{name}.rb", "class Buyer#{name}\n  def badge_#{name} = 1\nend\n"],
    ["app/models/now#{name}.rb", "class Now#{name} < ActiveSupport::CurrentAttributes\n  attribute :shopper\n  #{own}\nend\n"],
    ["app/models/desk#{name}.rb", fill.("class Desk#{name}\n  def serve\n    Now.shopper = Buyer#{name}.new\n    #{serve}\n    badge\n  end\n\n  #{desk}\n\n  def badge = Now.shopper.badge_#{name}\nend\n")]]
end.to_h) }.freeze
CASES = names.zip(FORMS).map { |name, (form, (*, value))| [form, nil, value, "Desk#{name}#badge"] }.freeze
