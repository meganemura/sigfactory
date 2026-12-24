OWN = "class Now < ActiveSupport::CurrentAttributes\n  attribute :shopper\nend\n"
DESK = "class Desk\n  def serve\n    Now.shopper = Buyer.new\n    badge\n  end\n\n  def badge = Now.shopper.badge\nend\n"
def form(body = "", own: "", desk: "", more: {}) = { "app/models/buyer.rb" => "class Buyer\n  def badge = 1\nend\n", "app/models/odd.rb" => "class Odd\n  def badge = :odd\nend\n",
  "app/models/now.rb" => OWN.sub("\nend\n", "\n#{own}end\n"), "app/models/desk.rb" => DESK.sub("    badge\n", "#{body}    badge\n").sub("  def badge", "#{desk}  def badge") }.merge(more)
FORMS = {
  "right" => form,
  "right, a callback" => form("    Now.after_reset { 1 }\n"),
  "attributes in after_reset" => form("    Now.after_reset { attributes[:shopper] = Odd.new }\n    Now.reset\n"),
  "attributes in resets" => form("    Now.resets { attributes[:shopper] = Odd.new }\n    Now.reset\n"),
  "a writer in after_reset" => form("    Now.after_reset { self.shopper = Odd.new }\n    Now.reset\n"),
  "a store in after_reset by a variable" => form("    Now.after_reset { @attributes[:shopper] = Odd.new }\n    Now.reset\n"),
  "a method named in after_reset" => form("    Now.after_reset(:fill)\n    Now.reset\n", own: "  private def fill = store_odd(attributes_of)\n  def attributes_of = 1\n  def store_odd(_) = self.shopper = Odd.new\n"),
  "reset at the end of a def named setup" => form("    setup.store(:shopper, Odd.new)\n", desk: "  def setup\n    Now.reset\n  end\n\n"),
  "reset in a block of the app's own before" => form("    before { Now.reset }.store(:shopper, Odd.new)\n", desk: "  def before = yield\n\n"),
  "an alias of reset" => form("    Now.clean.store(:shopper, Odd.new)\n", own: "  alias clean reset\n"),
  "an alias of attributes" => form("    Now.held[:shopper] = Odd.new\n", own: "  alias held attributes\n"),
  "a delegate to attributes" => form("    Now.store(:shopper, Odd.new)\n", own: "  delegate :store, to: :attributes\n"),
  "a delegate to reset" => form("    Now.store(:shopper, Odd.new)\n", own: "  delegate :store, to: :reset\n"),
  "a reset of its own with super" => form("    Now.clean.store(:shopper, Odd.new)\n", own: "  def reset = super\n  def clean = method_of\n  def method_of = instance_values[\"attributes\"]\n"),
  "a string with a word after the class" => form("    eval(\"one = Now if true; one.shopper = Odd.new\")\n"),
  "a string with the class before end" => form("    eval(\"def self.now_one; Now end; now_one.shopper = Odd.new\")\n"),
  "a symbol of the class" => form("    Object.const_get(:Now).shopper = Odd.new\n"),
}
