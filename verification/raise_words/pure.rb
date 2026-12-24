# Asks Raises alone, with no project: which texts leave `raise` free. A line
# that says "free" for a form whose value comes from a raise of its own is one
# to run in a shop. ruby -I<checkout>/lib pure.rb
require "sigfactory"
R = Sigfactory::Raises
OWN = "class Q\n  def get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n"
MOD = "module M\n  def get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\nclass Own\n  include M\nend\n"
WORDS = {
  control: "puts \"a \#{words.join}\"",
  strip: "Q.attr_accessor(\" \#{words.first}\".strip)",
  split: "Struct.new(*\"tip \#{words.join(\" \")}\".split.map(&:to_sym))",
  split_mail: "Data.define(*\"\#{words.join(\" \")} tip\".split.map(&:to_sym))",
  kept: "TEXT = \"tip \#{words.join(\" \")}\"\nQ.attr_reader(*TEXT.split)",
  slice: "Q.alias_method(\"a \#{words.first}\"[2..], :to_s)",
  scan: "\"a \#{words.first}\".scan(/\\w{3,}/) { |one| Q.attr_reader(one) }",
  code: "Q.class_eval \"def \#{words.first}(*) = 5\"",
  given: "take(\"def \#{words.first}(*) = 5\")",
  file: "File.write(\"a.rb\", \"class Q; def \#{words.first}(*) = 5; end\")",
  words_of: "Q.attr_reader(*%W[a \#{words.first}])",
  heredoc: "Q.attr_reader(*<<~T.split)\n  tip \#{words.first}\nT\n",
  symbol: "Q.attr_reader(:\"a \#{words.first}\")",
  each: "words.each { |one| Q.attr_reader(one) }",
  changed: "words.map!(&:to_sym)",
  block_read: "[1].each { Q.attr_reader(*words) }",
  percent_in_text: "Q.attr_reader(\"%.0s \#{words.first}\" % 1)"
}
SENTENCES = {
  control: "X = \"sorts 2 orders and does include them\"",
  no_sentence: "X = \"Thread.include(M)\"",
  template: "ERB.new(\"sorts 2 orders here <% Thread.include(M) %>\").result",
  inline: "class C < ApplicationController\n def show = render(inline: \"sorts 2 orders here <% Thread.include(M) %>\")\nend",
  first_line_off: "X = \"sorts 2 orders here\\nThread.include(M)\"\nFile.write(\"a.rb\", X.lines.last)",
  after_end: "eval(\"Thread.include(M)\\n__END__\\nsorts 2 orders here\")",
  slim: "Slim::Template.new { \"p sorts 2 orders here\\n- Thread.include(M)\" }.render",
  runner: "system(\"bin/rails runner 'Thread.include(M)'\")",
  import: "module Z\n refine(Thread) { import_methods M }\nend",
  import_computed: "module Z\n send(\"ref\#{:ine}\", Thread) { import_methods M }\nend",
  import_public_send: "module Z\n send(NAME, Thread) { import_methods M }\nend"
}
ask = lambda { |name, given| R.send(name, *given) }
puts "spelled? (true closes)"
WORDS.each do |key, rest|
  tree = Prism.parse("words = %w[raise]\n#{rest}\n#{OWN}").value
  puts format("  %-16s %s", key, ask.(:spelled?, [tree, "raise", []]) ? "closed" : "FREE")
end
puts "lent (nil closes, M closes M)"
SENTENCES.each do |key, rest|
  texts = { "a.rb" => "#{MOD}#{rest}\n" }
  found = R.lent(texts, *([Set["M", "Own", "Q"]] * (R.method(:lent).parameters.size - 1)))
  puts format("  %-16s %s", key, found.nil? || found.include?("M") ? "closed" : "FREE")
end
