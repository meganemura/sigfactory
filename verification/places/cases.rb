# frozen_string_literal: true

# A tuple whose places move, by code that a list of reads by their names may
# not see: a method of the app with the name of a read, a lambda called with
# `[]`, a read that hands its argument on, and a read that gives its receiver
# back. For bin/probe. Each run gives 1.5 or :changed at the first place,
# where 7.5.divmod(2) has 3.
def self.q(body, head = "def run") = "class Q\n  #{head}\n    a = 7.5.divmod(2)\n#{body.gsub(/^/, "    ")}\n  end\nend\n"
def self.with(more, body) = "class Cut\n#{more.gsub(/^/, "  ")}\nend\nclass Q\n  def run\n    a = 7.5.divmod(2)\n#{body.gsub(/^/, "    ")}\n    a.first\n  end\nend\n"

READS = %w[select fetch map sum first reverse rotate take drop count min max sort compact flatten merge except include? find dig zip key values].freeze
OWN = READS.map { |name| ["a method of the app called #{name}", with("def #{name}(list) = list.shift", "Cut.new.#{name}(a)"), "Q.new.run", "Q#run"] }

SELVES = {
  "to_a" => "a.to_a.shift", "to_ary" => "a.to_ary.shift", "itself" => "a.itself.shift", 
  "to_a under a name" => "b = a.to_a\nb.shift", "each" => "a.each { 1 }.shift",
  "each_with_index" => "a.each_with_index { 1 }.shift", "reverse_each" => "a.reverse_each { 1 }.shift", "each_entry" => "a.each_entry { 1 }.shift",
  "each_slice" => "a.each_slice(1) { 1 }.shift", "each_index" => "a.each_index { 1 }.shift", "each sent" => "a.each { 1 }.public_send(:fill, :changed)",
  "each_with_object" => "a.each_with_object(a) { |_, all| all.public_send(:fill, :changed) }", "to_enum" => "a.to_enum.each { 1 }.shift",
  "each_entry of an enumerator" => "a.each.with_index { 1 }.shift", "in a list" => "[a].first.shift", "in a list by last" => "[1, a].last.shift", "in a hash" => "{ k: a }[:k].shift",
  "in a hash by fetch" => "{ k: a }.fetch(:k).shift", "in a hash by values" => "{ k: a }.values.each(&:shift)", "in a hash by each_value" => "{ k: a }.each_value(&:shift)",
  "in a hash by each" => "{ k: a }.each { |_, b| b.shift }", "in a list by dig" => "[[a]].dig(0, 0).shift", "in a list by flatten" => "[[a]].flatten(1).first.shift",
  "in a list by max_by" => "[a].max_by(&:size).shift", "in a list by find" => "[a].find { true }.shift", "in a list by group_by" => "[a].group_by(&:size).each_value { |all| all.first.shift }",
  "in a list by partition" => "[a].partition { true }.first.first.shift", "in a list by to_h" => "[[:k, a]].to_h[:k].shift", "in a list by zip" => "[1].zip([a]).first.last.shift",
  "in a list by plus" => "([a] + [[1, 2.5]]).first.shift", "in a list by sent" => "[a].first.public_send(:fill, :changed)", "in a pattern" => "[a] => [b]\nb.shift", "in a pattern with a name" => "a => [Integer | Float, *] => b\nb.shift",
  "in a case" => "case a\nin [_, _] => b then b.shift\nend", "in a splat" => "b, = *[a]\nb.shift", "in a multiple write" => "b, c = a, 1\nb.shift\nc", "in a for" => "for b in [a] do b.shift end",
  "in an or" => "(a || [1]).shift", "in an and" => "(a && a).shift", "in a test" => "(a.any? ? a : [1]).shift", "in a begin" => "begin a end.shift", "in a string" => "\"\#{a.shift}\"",
}.map { |name, body| [name, q("#{body}\na.first"), "Q.new.run", "Q#run"] }

HANDED = {
  "fetch's default" => "Hash.new.fetch(:k, a).public_send(:fill, :changed)", "fetch's default of a list" => "[].fetch(0, a).shift", "inject's start" => "[1].inject(a) { |all, _| all.shift; all }",
  "inject's start sent" => "[1].inject(a) { |all, _| all.public_send(:fill, :changed); all }", "reduce's start" => "[1].reduce(a) { |all, _| all.shift; all }", "each_with_object of a list" => "[1].each_with_object(a) { |_, all| all.shift }",
  "each_with_object sent" => "[1].each_with_object(a) { |_, all| all.public_send(:fill, :changed) }", "inject by a name that takes" => "[3].inject(a, :delete)",
  "reduce by a name" => "[0].reduce(a, :delete_at)", "each_with_object's result" => "[1].each_with_object(a) { 1 }.shift", "inject's result" => "[1].inject(a) { |all, _| all }.shift",
  "a lambda by brackets" => "cut = ->(b) { b.shift }\ncut[a]", "a lambda by brackets sent" => "cut = ->(b) { b.public_send(:fill, :changed) }\ncut[a]", "a lambda by call" => "cut = ->(b) { b.shift }\ncut.call(a)", "a lambda by a dot" => "cut = ->(b) { b.shift }\ncut.(a)",
  "a lambda by yield" => "cut = ->(b) { b.shift }\ncut.yield(a)", "a lambda by ===" => "cut = ->(b) { b.shift }\ncut === a", "a lambda in a case" => "case a\nwhen ->(b) { b.shift } then 1\nend", "a lambda in a pattern" => "case a\nin ^(->(b) { b.shift }) then 1\nelse 2\nend",
  "a lambda in a list" => "[->(b) { b.shift }].first[a]", "a lambda composed" => "cut = ->(b) { b } >> ->(b) { b.shift }\ncut[a]", "a method object by brackets" => "cut = method(:trim)\ncut[a]", "a symbol by brackets" => ":shift.to_proc[a]",
  "a hash's default" => "Hash.new { |_, b| b.shift }[a]", "a hash's default by dig" => "Hash.new { |_, b| b.shift }.dig(a)", "a hash's default by values_at" => "Hash.new { |_, b| b.shift }.values_at(a)", "a hash by a block of fetch" => "{}.fetch(a) { |b| b.shift }",
  "in a list to a method" => "trim_first([a])", "in a hash to a method" => "trim_value({ k: a })", "in a list of lists" => "trim_deep([[a]])", "in a list to a lambda" => "cut = ->(all) { all.first.shift }\ncut.call([a])", "in a keyword" => "trim_key(k: a)", "in an array of a call" => "trim_first(Array.new(1) { a })",
  "in a splat" => "trim(*[a])", "in a mapped list" => "trim_first([1].map { a })", "by yield" => "give(a) { |b| b.shift }", "by yield sent" => "give(a) { |b| b.public_send(:fill, :changed) }", "by a block" => "hold { a }.shift", "by a block sent" => "hold { a }.public_send(:fill, :changed)",
}.map do |name, body|
  helpers = "  def trim(list) = list.shift\n  def trim_first(all) = all.first.shift\n  def trim_value(all) = all[:k].shift\n  def trim_deep(all) = all[0][0].shift\n  def trim_key(k:) = k.shift\n  def give(one) = yield(one)\n  def hold = yield\n"
  ["handed: #{name}", "class Q\n#{helpers}  def run\n    a = 7.5.divmod(2)\n#{body.gsub(/^/, "    ")}\n    a.first\n  end\nend\n", "Q.new.run", "Q#run"]
end

OPERATORS = %w[== + - & | * <=> === =~ equal? eql?].map { |name| ["a method of the app called #{name}", with("def #{name}(list) = list.shift", name.match?(/\w/) ? "Cut.new.#{name}(a)" : "Cut.new #{name} a"), "Q.new.run", "Q#run"] }

CONTROLS = {
  "first" => "a.first", "a copy changed" => "a.dup.shift\na.first", "each" => "a.each { |x| x.to_s }\na.first", "a map" => "a.map(&:to_s)\na.first", "a lambda that reads" => "read = ->(b) { b.size }\nread[a]\na.first",
}.map { |name, body| ["control: #{name}", q(body), "Q.new.run", "Q#run"] }

CASES = (OWN + SELVES + HANDED + OPERATORS + CONTROLS).freeze
