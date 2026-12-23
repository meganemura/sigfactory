# frozen_string_literal: true

# A string of code with a parameter in it calls what the code says once each
# caller's symbol stands there, and no other method. A copy of its own, since
# a send of another file that is not settled may run the macro with any name.
# SC2 is the control, which keeps its type. Each macro takes two arguments,
# since the shop's gems send names of their own with one.
crate = ->(name, code, more = "") { "class #{name}\n  def one = held_#{name.downcase}(1)\n\n  #{code}\n\n  private\n\n  def held_#{name.downcase}(item) = @kept = item\nend\n#{more}" }
FORMS = {
  "app/models/coded.rb" => crate.("Coded", "def self.relay_coded(target, kept)\n    class_eval \"def go\\n  \#{target}(:odd)\\nend\"\n  end\n  relay_coded :held_coded, 1"),
  "app/models/filled.rb" => crate.("Filled", "def self.relay_filled(target, kept)\n    class_eval \"def go\\n  \#{target}\\nend\"\n  end\n  relay_filled :to_s, 1")
}.freeze
# The shop's vendored library mixes modules of its own into Rails, whose
# other methods no text of the app shows, so this copy goes without that.
TRACKING = File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__)).lines.grep_v(/on_load\(:action_mailer\)/).join
SHOP = { "write" => FORMS.merge("vendor/tracking/tracking.rb" => TRACKING) }.freeze
CASES = [
  ["SC1 a name in a string", nil, ":odd", "Coded#held_coded"],
  ["SC2 a string with another name in it", nil, "1", "Filled#held_filled"]
].freeze
