# frozen_string_literal: true

# The check of a file with `x ||= raise(...)` against the check of the same
# file with `x or  raise(...)` written by hand, on every reader that reads a
# file again. A line that only one of them reports is printed.
#
#   SIGFACTORY=<checkout> CHECKER=scarp ruby verification/or_raise/twins.rb APP
#
# APP is a copy of the fixture shop with its database. Order#note is a String
# or nil, Order#status a String.
require "open3"
DESK = {
  "a guard, right" => "note = order.note\nnote W raise(\"none\")\nnote.upcase",
  "a guard, misspelled" => "note = order.note\nnote W raise(\"none\")\nnote.upcsae",
  "a parameter, misspelled" => ["(order, name = nil)", "name W raise(\"none\")\nname.upcsae\norder.note.upcase"],
  "a nil that is left" => "note = order.note\nnote W raise(\"none\") if order.status == \"a\"\nnote.upcase",
  "a nil that is left, in a branch" => "note = order.note\nif order.status == \"a\"\n  note W raise(\"none\")\nend\nnote.upcase",
  "a nil after another write" => "note = order.note\nnote W raise(\"none\")\nnote = order.note\nnote.upcase",
  "a nil of another local" => "note = order.note\nother = order.note\nnote W raise(\"none\")\nother.upcase",
  "a rand beside it" => "note = order.note\nnote W raise(\"none\")\nn = rand(1..6)\nnote * (n + 1)",
  "a rand beside it, a nil left" => "note = order.note\nn = rand(1..6)\nnote W raise(\"none\") if n + 1 > 3\nnote.upcase",
  "a rand in the local" => "n = rand(1..6)\nn W raise(\"none\")\nn + 1",
  "a rand of a value in the local" => "n = rand(1..order.total)\nn W raise(\"none\") if order.note\nn + 1",
  "a rand of a value, misspelled" => "n = rand(1..order.total)\nn W raise(\"none\")\nn.pluss(1)",
  "a reader test beside it" => "note = order.note\nnote W raise(\"none\")\nif order.note\n  order.note.upcase\nend\nnote.size",
  "a reader test before it" => "if order.note\n  note = order.note\n  note W raise(\"none\")\n  order.note.upcase\nend\norder.note.upcase",
  "a reader test, the nil left" => "note = order.note\nif order.note\n  note W raise(\"none\") if order.total > 1\nend\nnote.upcase",
  "a wrapped list" => "all = Array(order.settings_of)\nfirst = all.first\nfirst W raise(\"none\")\nfirst.upcase\nall.map { _1.size }",
  "a list's first" => "first = [order.note].first\nfirst W raise(\"none\")\nfirst.upcase",
  "a find" => "one = Order.find_by(id: 1)\none W raise(ActiveRecord::RecordNotFound)\none.note.upcase",
  "a find, a column misspelled" => "one = Order.find_by(id: 1)\none W raise(ActiveRecord::RecordNotFound)\none.noet",
  "a block" => "[order].map { |one| note = one.note\n  note W raise(\"none\")\n  note.upcase }",
  "a block that writes it" => "note = nil\n[order].each { |one| note = one.note }\nnote W raise(\"none\")\nnote.upcase",
  "a block after it" => "note = order.note\nnote W raise(\"none\")\n[1].each { note.upcase }\n[1].each { note.upcsae }",
  "a loop" => "note = order.note\n3.times do\n  note W raise(\"none\")\n  note = order.note\nend\nnote.upcase",
  "a while" => "note = order.note\nwhile order.total > 1\n  note W raise(\"none\")\n  note.upcase\n  note = nil\nend\nnote",
  "a rescue around" => "note = order.note\nbegin\n  note W raise(\"none\")\nrescue StandardError\n  1\nend\nnote.upcase",
  "a rescue around, right after" => "note = order.note\nbegin\n  note W raise(\"none\")\n  note.upcase\nrescue StandardError\n  note.upcase\nend",
  "a case" => "note = order.note\ncase order.total\nwhen 1 then note W raise(\"none\")\nelse note = \"a\"\nend\nnote.upcase",
  "never nil" => "status = order.status\nstatus W raise(\"none\")\nstatus.upcase",
  "always nil" => "note = nil\nnote W raise(\"none\")\nnote.upcase",
  "a value used" => "note = order.note\nother = (note W raise(\"none\"))\nother.upcase",
  "a value used, misspelled" => "note = order.note\nother = (note W raise(\"none\"))\nother.upcsae",
  "two on a line" => "note = order.note; other = order.note\nnote W raise(\"none\"); other W raise(\"none\")\nnote.upcase + other.upcase",
  "abort" => "note = order.note\nnote W abort(\"none\")\nnote.upcase",
  "throw" => "note = order.note\ncatch(:out) do\n  note W throw(:out)\n  note.upcase\nend",
  "a message over lines" => "note = order.note\nnote W raise(\n  ArgumentError,\n  \"none\"\n)\nnote.upcase",
  "a message with a refusal" => "note = order.note\nnote W raise(\"none \#{order.noet}\")\nnote.upcase",
  "a heredoc" => "note = order.note\nnote W raise(<<~TEXT)\n  none\nTEXT\nnote.upcase",
  "a begin" => "note = order.note\nnote W begin\n  order.touch\n  raise \"none\"\nend\nnote.upcase",
  "a number" => "total = order.coupon&.percent\ntotal W raise(\"none\")\ntotal + 1",
  "a number handed on" => "total = order.coupon&.percent\ntotal W raise(\"none\")\nInteger.sqrt(total)",
  "a nil handed on" => "total = order.coupon&.percent\nInteger.sqrt(total)\ntotal W raise(\"none\")\ntotal + 1",
  "false" => "seen = [true, false, nil].sample\nseen W raise(\"none\")\nseen & true",
  "a nil of the local's own call, in a test" => "code = Order.first&.note\nif order.note\n  code W raise(\"none\")\n  code[0].upcase\n  order.note.upcase\nend",
  "a nil handed on from it, in a test" => "code = Order.first&.note\nif order.note\n  code W raise(\"none\")\n  Integer.sqrt(code.index(\"a\"))\n  order.note.upcase\nend",
  "a nil of a record's column, in a test" => "one = Order.find_by(id: 1)\nif order.note\n  one W raise(ActiveRecord::RecordNotFound)\n  one.note.upcase\n  order.note.upcase\nend",
  "a nil of a record's column, after a test" => "one = Order.find_by(id: 1)\none W raise(ActiveRecord::RecordNotFound)\nraise(\"x\") unless order.note\none.note.upcase\norder.note.upcase",
}.freeze
# On Order itself, where the check reads the file a third time for a test
# that speaks of a reader without naming it alone (`coupon&.percent`).
ORDER = {
  "a nil of the local's own call, in such a test" => "code = note\nif coupon&.percent\n  code W raise(\"none\")\n  Integer.sqrt(code.index(\"a\"))\n  coupon.code\nend",
  "a nil of the local's own call, after such a test" => "code = note\ncoupon.code if coupon&.percent\ncode W raise(\"none\")\ncode[0].upcase",
  "a nil of the local itself, after such a test" => "code = note\nreturn unless coupon&.percent\ncode W raise(\"none\") if total\ncoupon.code\ncode.upcase",
  "right, after such a test" => "code = note\nreturn unless coupon&.percent\ncode W raise(\"none\")\ncoupon.code\ncode.upcase"
}.freeze
NAMES = [*DESK.keys, *ORDER.keys].freeze

# The defs of the bodies, numbered from first.
def defs(bodies, first, write, head = "", lead = "")
  bodies.values.each_with_index.map do |body, i|
    takes, body = body if body.is_a?(Array)
    "  def twin_#{first + i}#{takes || head}\n#{lead}#{body.gsub(/\bW /, "#{write} ").gsub(/^(?=.)/, "    ")}\n  end\n"
  end.join
end

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
order = File.join(app, "app/models/order.rb")
plain = File.read(order)
said = ["||=", "or "].map do |write|
  texts = {
    "app/models/twin_desk.rb" => "class TwinDesk\n#{defs(DESK, 0, write, "(order)", "    order = Order.find(1)\n")}end\n",
    "app/models/order.rb" => plain.sub(/^end\s*\z/, "\n#{defs(ORDER, DESK.size, write)}end\n")
  }
  texts.each { |path, text| File.write(File.join(app, path), text) }
  run = ->(*args) { Open3.capture3({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", *args, chdir: app) }
  run.call("rbs")
  out, err, = run.call("check", "--no-baseline", *texts.keys)
  warn err.lines.last(5).join unless texts.keys.all? { out.include?(_1) }
  starts = texts.transform_values { |text| text.lines.each_with_index.filter_map { |line, i| [i + 1, $1.to_i] if line =~ /def twin_(\d+)/ } }
  out.scan(/^(app\S+?):(\d+):\d+: (.*)$/).filter_map do |path, line, words|
    from, number = starts.fetch(path).reverse.find { _1.first <= line.to_i }
    [NAMES[number], line.to_i - from, words] if number
  end
ensure
  File.write(order, plain)
end
ours, hand = said
puts "#{NAMES.size} bodies: #{ours.size} refusals with ||=, #{hand.size} with or"
(ours - hand).each { puts "  only with ||=  #{_1.join(" | ")[0, 200]}" }
(hand - ours).each { puts "  only with or   #{_1.join(" | ")[0, 200]}" }
hand.each { puts "  with or        #{_1.join(" | ")[0, 170]}" } if ENV["ALL"]
