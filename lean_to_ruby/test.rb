# frozen_string_literal: true

require_relative "graph"

source = File.join(__dir__, "Example.lean")
decls = LeanToRuby.extract(source, %w[Shop.remaining Shop.perBox Shop.label])
ruby = LeanToRuby::Graph.new("Shop", [], decls).generate("Inventory")
Dir.mktmpdir do |dir|
  path = File.join(dir, "inventory.rb")
  File.write(path, ruby)
  require path
end

answers = LeanToRuby.run("lean", "--run", source).lines(chomp: true)
labels = answers.pop(2)
raise "missing samples" unless answers.length == 16
answers.each do |line|
  stock, amount, remaining, per_box = line.split.map { Integer(_1) }
  raise line unless Inventory.remaining(stock, amount) == remaining
  raise line unless Inventory.per_box(stock, amount) == per_box
end
raise "labels" unless [Inventory.label(false), Inventory.label(true)] == labels

begin
  LeanToRuby::Graph.new("Shop", [], [["bad", [], ["unsupported"]]]).generate("Broken")
  raise "unsupported instruction accepted"
rescue LeanToRuby::Unsupported
  puts "34 matches and one expected rejection"
end
