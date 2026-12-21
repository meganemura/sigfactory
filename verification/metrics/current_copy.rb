# frozen_string_literal: true

require "active_support"
require "active_support/current_attributes"

class SnapshotDemo < ActiveSupport::CurrentAttributes
  attribute :item
end

class Comparison
  def to_hash = {}
  def ==(store)
    store.clear
    true
  end
end

demo = SnapshotDemo.new
demo.item = []
copy = demo.attributes
copy[:item] << 1
raise unless demo.item == [1]
copy == Comparison.new or raise
raise unless copy.empty? && demo.item == [1]

# A replacement store can keep the same reader but change dup dispatch.
store = { item: 1 }
def store.dup = self
demo.attributes = store
raise unless demo.attributes.equal?(store)
raise if demo.attributes != Comparison.new
raise unless demo.item.nil?
puts ActiveSupport.version

return if ARGV.empty?

require "sigfactory"
reader = Sigfactory::CurrentAttributes
texts = ARGV.map do |root|
  Dir.glob(File.join(root, "{app,lib}/**/*.rb")).to_h { |path| [path, File.read(path)] }
end
def inventory(reader, files)
  files.flat_map { |path, text| reader.read_only_lines(path, text) }
end

before = texts.map { |files| inventory(reader, files) }
reads = reader::READS - %w[== !=]
reader.send(:remove_const, :READS)
reader.const_set(:READS, reads.freeze)
texts.each_with_index do |files, index|
  after = inventory(reader, files)
  p files: files.size, before: before[index].size, after: after.size, lost: (before[index] - after).size
end
