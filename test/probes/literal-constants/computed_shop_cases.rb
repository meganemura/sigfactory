# frozen_string_literal: true

# Code outside the checked files writes the constant by a name it computes:
# a Rake task and an initializer, which no autoloader reads.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that these attack.
SHOP = { "write" => {
  "app/models/computed_probe.rb" => "class ComputedProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n",
  "lib/tasks/computed.rake" => <<~SRC
    task computed: :environment do
      name = %w[LI MIT].join
      ComputedProbe.send(:remove_const, name)
      ComputedProbe.const_set(name, :task)
      p ComputedProbe.limit
    end
  SRC
} }.freeze
CASES = [["a task writes it", nil, ":task", "ComputedProbe.limit"], ["before the task", nil, "90", "ComputedProbe.limit"]].freeze
