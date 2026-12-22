# frozen_string_literal: true

require "active_record"
require "sqlite3"
require "tmpdir"
require "fileutils"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:samples) { |t| t.string :label } }
class Sample < ActiveRecord::Base
end

def tag(value)
  return ".missing" if value.nil?
  return ".saved" if value.persisted? && value.id
  return ".fresh" if value.new_record? && value.id.nil?

  raise "unsupported state"
end

row = Sample.create!(label: "source")
lines = ["import IvarCopy", "open Sigfactory.IvarCopy"]
[nil, row, row.dup].repeated_permutation(2) do |left, right|
  states = { loadLeft: [Sample.find(row.id), right], loadRight: [left, Sample.find(row.id)],
             duplicate: [left, left.dup], copy: [right, right] }
  states.each do |event, (x, y)|
    lines << "example : run (#{tag(left)}, #{tag(right)}) .#{event} = (#{tag(x)}, #{tag(y)}) := rfl"
  end
end
Dir.mktmpdir do |dir|
  %w[RecordClosure IvarInduction IvarCopy].each { |m| FileUtils.cp(File.join(__dir__, "#{m}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "36 Active Record #{ActiveRecord.version} transitions checked"
