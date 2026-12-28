# frozen_string_literal: true

require "tmpdir"
require_relative "../../lib/sigfactory/parameters"
require_relative "../../lib/sigfactory/redefined"

# Replay the Ruby decisions in Lean. A regular expression is a Ruby input,
# so the model receives the independently computed selector match.
random = Random.new(12_049)
pick = ->(a) { a.sample(random: random) }
owners = [nil, [], ["Order"], ["Cart"], ["Order", "Cart"]]
names = [nil, [], ["price"], ["total", /\Apr/], [/ice\z/]]
side = [true, false, nil]
option = ->(x) { x.nil? ? "none" : "(some #{x.inspect})" }
row = lambda do |os, methods|
  Sigfactory::Redefined::Definition.new("cart.rb", 0, 1, os, pick.(side), methods, "def", true, true)
end
lines = [File.read(File.join(__dir__, "DefinitionRead.lean")), "open Sigfactory.DefinitionRead"]
512.times do
  write = row.(pick.(owners), pick.(names))
  name = pick.(%w[price total cost])
  read = row.(pick.(owners), [name]) if random.rand(3).positive?
  matched = write.names&.any? { |pattern| pattern === name }
  w = "⟨#{option.(write.owners)}, #{option.(write.singleton)}, #{option.(matched)}⟩"
  q = read ? "(some ⟨#{(read.owners || []).inspect}, #{option.(read.singleton)}⟩)" : "none"
  result = Sigfactory::ClosedWorld.hits?(write, name, read)
  lines << "#guard hits #{w} #{q} == #{result}"
end
Dir.mktmpdir do |dir|
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  system("lean", file, exception: true)
end
puts "512 definition reads agreed"
