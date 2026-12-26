# frozen_string_literal: true

# A collection that code changes where no call in the text says so: the
# value of a block, an early exit, a pattern, the `===` of a case, a list it
# stands in. The checker keeps the type of a tuple's places, and of a list's
# elements, through all of them. The controls leave the value where it is.
def self.q(body) = "class Q\n  def hold = yield\n  def run\n#{body.gsub(/^/, "    ")}\n  end\nend\n"

TUPLE = {
  "a block" => "hold { a }.shift", "a block of a library" => "[1].map { a }.each(&:shift)", "break" => "b = Hash.new.fetch(:key) { break a }\nb.public_send(:fill, :changed)",
  "next" => "b = Hash.new.fetch(:key) { next a }\nb.public_send(:fill, :changed)", "a lambda given as a block" => "b = Hash.new.fetch(:key, &->(_) { a })\nb.public_send(:fill, :changed)",
  "a return of a lambda" => "read = -> { return a }\nread.call.shift", "a pattern" => "a => [_, _] => b\nb.shift", "a pattern of a case" => "case a\nin [_, _] => b then b.shift\nend",
  "a lambda a case asks" => "case a\nwhen ->(b) { b.shift } then 1\nend", "a lambda a pattern asks" => "case a\nin ^(->(b) { b.shift }) then 1\nelse 2\nend",
  "to_a" => "a.to_a.shift", "to_a in a block" => "hold { a.to_a }.shift", "to_a under another name" => "b = a.to_a\nhold { b }.shift", "each in a block" => "hold { a.each { 1 } }.shift",
  "a multiple write in a block" => "hold { x, y = a }.shift", "a for in a block" => "hold { for x in a do 1 end }.shift",
  "a comparison with an object of the app" => "a == Cut.new"
}.map { |name, body| ["a tuple: #{name}", "class Cut\n  def to_ary = [1]\n  def ==(other) = other.shift\nend\n#{q("a = 7.5.divmod(2)\n#{body}\na.first")}", "Q.new.run", "Q#run"] }

NESTED = {
  "a block" => "hold { xs.last }.shift\nxs.map { |x, _| x }.first", "a block under each" => "xs.each { |b| hold { b }.shift }\nxs.map { |x, _| x }.first"
}.map { |name, body| ["a tuple in a list: #{name}", q("xs = [7.5].map { |x| x.divmod(2) }\n#{body}"), "Q.new.run", "Q#run"] }

LIST = {
  "a block" => "hold { xs } << \"a\"", "break" => "b = Hash.new.fetch(:key) { break xs }\nb.public_send(:push, \"a\")", "a lambda a case asks" => "case xs\nwhen ->(b) { b.push(\"a\") } then 1\nend",
  "a lambda a pattern asks" => "case xs\nin ^(->(b) { b.push(\"a\") }) then 1\nelse 2\nend"
}.map { |name, body| ["a list: #{name}", q("xs = [1]\n#{body}\nxs.last"), "Q.new.run", "Q#run"] }

CONTROLS = {
  "a tuple under another name" => "a = 7.5.divmod(2)\nb = a\nb.first", "a tuple in a test" => "a = 7.5.divmod(2)\na.first if a && a.any?", "a tuple in a string" => "a = 7.5.divmod(2)\n\"\#{a}\"\na.first",
  "a tuple compared" => "a = 7.5.divmod(2)\na.first if a == [1, 2]", "a tuple read in a block" => "a = 7.5.divmod(2)\n[1].map { a.first }\na.first", "a list read in a block" => "xs = [1]\n[1].map { xs.size }\nxs.last"
}.map { |name, body| ["control: #{name}", q(body), "Q.new.run", "Q#run"] }

CASES = (TUPLE + NESTED + LIST + CONTROLS).freeze
