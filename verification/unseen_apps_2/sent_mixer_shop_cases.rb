# frozen_string_literal: true

# As sent_mixer_cases.rb in the booted Shop, where a module mixed into what no text names counts by its
# names. One form a shop (ONLY); every form but the right ones puts another `title` in front.
root = ENV.fetch("SHOP_FROM", File.expand_path("../../test/fixture/shop", __dir__))
base = {
  "vendor/tracking/tracking.rb" => File.read("#{root}/vendor/tracking/tracking.rb").lines.grep_v(/on_load\(:action_mailer\)/).join,
  "app/models/dry_crate.rb" => "class DryCrate\n  def title = \"a\"\n  def size = 1\nend\n",
  "app/models/dry_front.rb" => "module DryFront\n  def size = 2\nend\n",
  "app/models/dry_loud.rb" => "module DryLoud\n  def title = 1\nend\n"
}
boot = ->(text, more = {}) { base.merge({ "config/initializers/dry.rb" => "Rails.application.config.to_prepare do\n  #{text}\nend\n" }, more) }
front = ->(text) { { "app/models/dry_front.rb" => "module DryFront\n  def size = 2\n#{text}end\n" } }
kept = ->(text) { { "app/models/dry_kept.rb" => text } }
send_front = "[DryCrate].first.send(:prepend, DryFront)"
FORMS = {
  "sm_right" => [boot.(send_front), "\"a\""],
  "sm_right_place" => [boot.("[DryCrate].first.send(:prepend, Module.new { def size = 2 })"), "\"a\""],
  "sm_right_concern" => [base.merge(kept.("module DryKept\n  extend ActiveSupport::Concern\n  included { prepend DryFront }\nend\n"), "app/models/dry_crate.rb" => "class DryCrate\n  include DryKept\n  def title = \"a\"\n  def size = 1\nend\n"), "\"a\""],
  "sm_hook" => [boot.(send_front, front.("  def self.prepended(base) = base.define_method(:title) { 1 }\n")), "1"],
  "sm_hook_mix" => [boot.(send_front, front.("  def self.prepended(base) = base.prepend(DryLoud)\n")), "1"],
  "sm_hook_list" => [boot.(send_front, front.("  def self.prepended(base) = %w[title].each { |n| base.define_method(n) { 1 } }\n")), "1"],
  "sm_other_constant" => [boot.("[DryCrate].first.send(:prepend, DryKept::Front)", kept.("module DryKept\n  Front = DryLoud\nend\n")), "1"],
  "sm_inner_constant" => [boot.("DryKept.go([DryCrate].first)", kept.("module DryKept\n  DryFront = DryLoud\n  def self.go(k) = k.send(:prepend, DryFront)\nend\n")), "1"],
  "sm_inner_included" => [boot.("DryKept.go([DryCrate].first)", kept.("module DryKept\n  include DryHas\n  def self.go(k) = k.send(:prepend, DryFront)\nend\n").merge("app/models/dry_has.rb" => "module DryHas\n  DryFront = DryLoud\nend\n")), "1"],
  "sm_inner_set" => [boot.("DryKept.const_set(:DryFront, DryLoud)\n  DryKept.go([DryCrate].first)", kept.("module DryKept\n  def self.go(k) = k.send(:prepend, DryFront)\nend\n")), "1"],
  "sm_inner_set_send" => [boot.("DryKept.send(:const_set, \"Dry\" + \"Front\", DryLoud)\n  DryKept.go([DryCrate].first)", kept.("module DryKept\n  def self.go(k) = k.send(:prepend, DryFront)\nend\n")), "1"],
  "sm_inner_concern" => [base.merge(kept.("module DryKept\n  extend ActiveSupport::Concern\n  included { prepend DryFront }\n  module DryFront\n    def title = 1\n  end\nend\n"), "app/models/dry_crate.rb" => "class DryCrate\n  include DryKept\n  def title = \"a\"\n  def size = 1\nend\n"), "1"],
  "sm_inner_const" => [base.merge(kept.("module DryKept\n  extend ActiveSupport::Concern\n  DryFront = DryLoud\n  included { prepend DryFront }\nend\n"), "app/models/dry_crate.rb" => "class DryCrate\n  include DryKept\n  def title = \"a\"\n  def size = 1\nend\n"), "1"],
  "sm_inner_below" => [base.merge(kept.("module DryKept\n  extend ActiveSupport::Concern\n  included { prepend DryFront }\nend\n"), "app/models/dry_kept/dry_front.rb" => "module DryKept::DryFront\n  def title = 1\nend\n", "app/models/dry_crate.rb" => "class DryCrate\n  include DryKept\n  def title = \"a\"\n  def size = 1\nend\n"), "1"],
  "sm_place_hook" => [boot.("[DryCrate].first.send(:prepend, Module.new { def size = 2 }.tap { |m| m.define_method(:title) { 1 } })"), "1"],
  "sm_place_in" => [boot.("[DryCrate].first.send(:prepend, Module.new { include DryLoud })"), "1"],
  "sm_place_def" => [boot.("[DryCrate].first.send(:prepend, Module.new { def size = self.class.define_method(:title) { 1 } })\n  DryCrate.new.size\n  DryCrate.send(:prepend, DryFront)", {}), "1"],
  "sm_place_title" => [boot.("[DryCrate].first.send(:prepend, Module.new { def title = 1 })"), "1"],
  "sm_later" => [boot.("DryFront.send(:include, DryLoud)\n  #{send_front}"), "1"],
  "sm_later_unnamed" => [boot.("[DryFront].first.send(:include, DryLoud)\n  #{send_front}"), "1"],
  "sm_later_place" => [boot.("[DryFront].first.send(:include, Module.new { def title = 1 })\n  #{send_front}"), "1"],
  "sm_opened" => [boot.("DryFront.class_eval { def title = 1 }\n  #{send_front}"), "1"],
  "sm_opened_name" => [boot.("DryFront.define_method([\"ti\", \"tle\"].join) { 1 }\n  #{send_front}"), "1"],
  "sm_features" => [boot.("DryLoud.send(:prepend_features, [DryCrate].first)"), "1"],
  "sm_exec" => [boot.("[DryCrate].first.class_exec(DryLoud) { |m| prepend m }"), "1"],
  "sm_spec_config" => [base.merge("spec/dry_spec.rb" => "require \"rspec\"\nRSpec.configure do |config|\n  config = DryCrate\n  config.prepend DryLoud\nend\n"), "\"a\""]
}.freeze
form = ENV.fetch("ONLY", "sm_right")
files, value = FORMS.fetch(form)
SHOP = { "config" => [], "write" => files }.freeze
CASES = [[form, "$given = DryCrate.new.title", value, "DryCrate#title"]].freeze
