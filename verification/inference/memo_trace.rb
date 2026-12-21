# frozen_string_literal: true

require_relative "../../lib/sigfactory"

# Loaded only in the disposable measurement subprocess. Preserve the gem
# decisions. The traces contain source data and must stay local.
module MemoTrace
  def memos(found, assignments)
    super.tap do |decisions|
      File.open("memo.jsonl", "a") do |io|
        io.puts JSON.generate(assignments.select { |a| decisions.values.any? { |name, _| a.name == name } }.map(&:to_h))
      end
    end
  end
end

module MemoCalls
  def call_coverage(paths)
    File.write("call-sites.json", JSON.generate(paths))
    super
  end
end

Sigfactory::Workspace.singleton_class.prepend(MemoTrace)
Sigfactory::Stats.singleton_class.prepend(MemoCalls)
