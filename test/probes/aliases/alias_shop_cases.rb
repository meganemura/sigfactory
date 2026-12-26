# frozen_string_literal: true

# An alias in a booted application: code that runs as the application
# starts, or a file that the check does not read, may give its name another
# body. Each case has a name of its own, since a definition of a name counts
# against every alias of it. The expression is the value a run gave.
CRATE = ->(name, at, more = "") { "class #{name}\n  def #{at}_from = 1\n  alias #{at}_kept #{at}_from\n  def #{at}_text = \"s\"\n#{more}end\n" }
SHOP = {
  "write" => {
    "app/services/crate_plain.rb" => CRATE.("CratePlain", "plain"),
    "app/services/crate_boot.rb" => CRATE.("CrateBoot", "boot"),
    "app/services/crate_task.rb" => CRATE.("CrateTask", "task"),
    "app/services/crate_copied.rb" => CRATE.("CrateCopied", "copied"),
    "app/services/crate_mixed.rb" => CRATE.("CrateMixed", "mixed", "  include CrateMixing\n"),
    "app/services/crate_mixing.rb" => "module CrateMixing\n  extend ActiveSupport::Concern\n  included { alias_method :mixed_kept, :mixed_text }\nend\n",
    "app/services/crate_held.rb" => "module CrateHeld\n  extend ActiveSupport::Concern\n  def held_from = 1\n  alias held_kept held_from\nend\n",
    "app/services/crate_holder.rb" => "class CrateHolder\n  include CrateHeld\n  def held_kept = \"s\"\nend\n",
    "app/models/crate_record.rb" => "class CrateRecord < Coupon\n  def record_from = 1\n  alias code record_from\n  alias to_param record_from\nend\n",
    "app/services/crate_chain.rb" => "class CrateChain\n  def chain_from = 1\n  alias chain_without chain_from\n  def chain_from = chain_without.to_s\nend\n",
    "config/initializers/crates.rb" => "Rails.application.config.to_prepare do\n  CrateBoot.alias_method(:boot_kept, :boot_text)\n  CrateCopied.class_eval { def copied_from = \"s\" }\nend\n",
    "lib/tasks/crates.rake" => "task(crates: :environment) { CrateTask.alias_method(:task_kept, :task_text) }\n"
  }
}.freeze
CASES = [
  ["alias", nil, "1", "CratePlain#plain_kept"],
  ["replaced by an alias of an initializer", nil, "\"s\"", "CrateBoot#boot_kept"],
  ["replaced by a task", nil, "\"s\"", "CrateTask#task_kept"],
  ["the def it copies replaced by an initializer", nil, "1", "CrateCopied#copied_kept"],
  ["replaced by the block of a concern", nil, "\"s\"", "CrateMixed#mixed_kept"],
  ["an alias of a concern", nil, "1", "CrateHeld#held_kept"],
  ["an alias over a column", nil, "1", "CrateRecord#code"],
  ["an alias over a method of Active Record", nil, "1", "CrateRecord#to_param"],
  ["an alias of a def written again", nil, "1", "CrateChain#chain_without"]
].freeze
