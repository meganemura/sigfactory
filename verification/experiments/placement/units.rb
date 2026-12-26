# frozen_string_literal: true

# Run the same three unit suites in a fresh child for each mutation. Keep
# exceptions separate from test failures so a broken edit cannot count.
require "minitest"
require "minitest/autorun"
def Minitest.autorun = nil
require "results_test"
require "called_ends_test"
require "placed_arguments_test"
require_relative "guards"
require_relative "edits"

STDOUT.sync = true
STDERR.sync = true
list = ARGV.empty? ? { "base" => nil }.merge(EDITS) : ARGV.to_h { [_1, EDITS.fetch(_1)] }
list.each do |label, edit|
  pid = fork do
    Guards.apply(*edit) if edit
    ok = Minitest.run(["--seed", "27"])
    exit! ok ? 0 : 1
  rescue StandardError, SyntaxError => e
    warn e.full_message
    exit! 2
  end
  status = Process.wait2(pid).last
  abort "failed to run #{label}" unless [0, 1].include?(status.exitstatus)
  abort "baseline failed" if !edit && !status.success?
  puts [label, status.exitstatus].join("\t")
end
exit! 0
