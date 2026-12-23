# frozen_string_literal: true

# A class method that sends a name its callers write (GivenNames#sent). Each
# body or caller here hands the send another name. Ruby runs the text and
# notes the names that public_send gets; one that the reader does not list,
# where it lists any, is a MISS.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 parameters.rb
$LOAD_PATH.unshift("#{ENV.fetch("SIGFACTORY")}/lib")
require "bundler/setup"
require "active_support/all"
require "sigfactory"
%w[outline closed_world given_names redefined].each { require "sigfactory/#{_1}" }

BODIES = {
  "plain" => "rows.public_send(side)", "assigned" => "side = :sum\n rows.public_send(side)", "or assigned" => "side &&= :sum\n rows.public_send(side)", "multiple" => "side, _ = :sum, 1\n rows.public_send(side)", "for" => "for side in [:sum] do rows.public_send(side) end",
  "rescue" => "begin\n raise \"sum\"\n rescue => side\n rows.public_send(side.message)\n end", "rescue, read later" => "begin\n raise \"sum\"\n rescue => side\n end\n rows.public_send(side)", "pattern" => "{ a: :sum } => { a: side }\n rows.public_send(side)", "pattern in case" => "case :sum\n in side then rows.public_send(side)\n end",
  "named capture" => "/(?<side>sum)/ =~ \"sum\"\n rows.public_send(side)", "assigned in a condition" => "rows.public_send(side) if (side = :sum)", "assigned in the receiver" => "(side = :sum; rows).public_send(side)", "assigned in the argument" => "rows.public_send(side = :sum)", "assigned in a later argument" => "rows.public_send(side, *(side = nil))",
  "assigned after in a loop" => "2.times.zip([1, 2]) and rows.public_send(side)\n side = :sum\n rows.public_send(side)", "while" => "n = 0\n while n < 2\n rows.public_send(side)\n side = :sum\n n += 1\n end", "retry" => "begin\n rows.public_send(side)\n raise \"a\" unless side == :sum\n rescue StandardError\n side = :sum\n retry\n end",
  "ensure" => "begin\n side = :sum\n ensure\n rows.public_send(side)\n end", "interpolated" => "rows.public_send(:\"\#{side}\")", "to_proc" => "rows.then(&side)", "splat" => "side = [:sum]\n rows.public_send(*side)", "operator write" => "side = side.to_s.then { :sum }\n rows.public_send(side)", "super" => "rows.public_send(side)", "swapped" => "rows, side = [1, 2], :sum\n rows.public_send(side)",
}.freeze
HEADS = {
  "required" => ["rows, side", "Page.load([1, 2], :first)"], "optional" => ["rows, side = :sum", "Page.load([1, 2], :first)\nPage.load([1, 2])"], "keyword" => ["rows, side:", "Page.load([1, 2], side: :first)"], "second default" => ["rows, side, more = (side = :sum)", "Page.load([1, 2], :first)"], "rest" => ["rows, *side", "Page.load([1, 2], :first)"],
  "post" => ["rows, *more, side", "Page.load([1, 2], :first)\nPage.load([1, 2], :first, :sum)"], "destructured" => ["(rows, side)", "Page.load([[1, 2], :first])"], "optional before" => ["rows, more = 1, side", "Page.load([1, 2], :first)\nPage.load([1, 2], :first, :sum)"], "shorthand" => ["rows, side", "side = :sum\nPage.load([1, 2], side)"],
  "send" => ["rows, side", "Page.load([1, 2], :first)\nPage.send(:load, [1, 2], :sum)"], "method object" => ["rows, side", "Page.load([1, 2], :first)\nPage.method(:load).call([1, 2], :sum)"], "class kept" => ["rows, side", "Page.load([1, 2], :first)\nkept = Page\nkept.load([1, 2], :sum)"], "class in a list" => ["rows, side", "Page.load([1, 2], :first)\n[Page].each { _1.load([1, 2], :sum) }"],
  "subclass" => ["rows, side", "Page.load([1, 2], :first)\nclass Leaf < Page\nend\nLeaf.load([1, 2], :sum)"], "object" => ["rows, side", "Page.load([1, 2], :first)\nPage.new.class.load([1, 2], :sum)"], "constant" => ["rows, side", "Page.load([1, 2], :first)\nLeaf = Page\nLeaf.load([1, 2], :sum)"], "own self" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\ndef self.go = load([1, 2], :sum)\nend\nPage.go"],
  "splat call" => ["rows, side", "Page.load([1, 2], :first)\nPage.load(*[[1, 2], :sum])"], "forwarded" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\ndef self.go(...) = load(...)\nend\nPage.go([1, 2], :sum)"], "delegated" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\ndelegate :load, to: :class\nend\nPage.new.load([1, 2], :sum)"], "const_get" => ["rows, side", "Page.load([1, 2], :first)\nObject.const_get(:Page).load([1, 2], :sum)"],
  "constantize" => ["rows, side", "Page.load([1, 2], :first)\n\"Page\".constantize.load([1, 2], :sum)"], "alias" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\nclass << self\nalias bring load\nend\nend\nPage.bring([1, 2], :sum)"], "string of another case" => ["rows, side", "Page.load([1, 2], :first)\n\"page\".classify.constantize.load([1, 2], :sum)"], "self returned" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\ndef self.me = self\nend\nPage.me.load([1, 2], :sum)"],
  "caller in a method" => ["rows, side", "def go(name) = Page.load([1, 2], name)\ngo(:first)\ngo(:sum)"], "caller with a ternary" => ["rows, side", "Page.load([1, 2], rand < 2 ? :sum : :first)"], "safe call" => ["rows, side", "Page.load([1, 2], :first)\nPage&.load([1, 2], :sum)"], "double colon" => ["rows, side", "Page.load([1, 2], :first)\n::Page::load([1, 2], :sum)"], "instance_eval" => ["rows, side", "Page.load([1, 2], :first)\nPage.instance_eval { load([1, 2], :sum) }"],
  "class_exec" => ["rows, side", "Page.load([1, 2], :first)\nPage.class_exec { load([1, 2], :sum) }"], "tap" => ["rows, side", "Page.load([1, 2], :first)\nPage.tap { |kind| kind.load([1, 2], :sum) }"], "itself" => ["rows, side", "Page.load([1, 2], :first)\nPage.itself.load([1, 2], :sum)"], "extended module" => ["rows, side", "Page.load([1, 2], :first)\nmodule Goes\ndef go = load([1, 2], :sum)\nend\nPage.extend(Goes)\nPage.go"],
  "inherited hook" => ["rows, side", "Page.load([1, 2], :first)\nclass Page\ndef self.inherited(kind) = kind.load([1, 2], :sum)\nend\nClass.new(Page)"], "curry" => ["rows, side", "Page.load([1, 2], :first)\nPage.public_method(:load).to_proc.(  [1, 2], :sum)"], "ObjectSpace" => ["rows, side", "Page.load([1, 2], :first)\nPage.allocate.singleton_class.superclass.load([1, 2], :sum)"], "descendants" => ["rows, side", "Page.load([1, 2], :first)\nclass Root\nend\nclass Leaf < Page\nend\nPage.subclasses.each { _1.load([1, 2], :sum) }"],
  "refinement" => ["rows, side", "Page.load([1, 2], :first)\n:sum.then { |name| Page.load([1, 2], name) }"], "a symbol that is changed" => ["rows, side", "name = :first\nPage.load([1, 2], name)\nname = :sum\nPage.load([1, 2], name)"], "a string" => ["rows, side", "Page.load([1, 2], \"first\".sub(\"first\", \"sum\"))"], "an array's element" => ["rows, side", "Page.load([1, 2], %i[sum].first)"],
}.freeze

given = Sigfactory::GivenNames
check = lambda do |label, text|
  next puts("SYNTAX #{label}") unless Prism.parse_success?(text)

  reader, writer = IO.pipe
  child = fork do
    $stderr.reopen(File::NULL)
    sent = []
    recorder = Module.new { define_method(:public_send) { |name, *rest, &block| sent << name.to_s; super(name, *rest, &block) } }
    Array.prepend(recorder)
    begin
      TOPLEVEL_BINDING.eval(text)
    rescue Exception # rubocop:disable Lint/RescueException
      nil
    end
    writer.write(Marshal.dump(sent.uniq))
    exit!(0)
  end
  writer.close
  sent = Marshal.load(reader.read)
  Process.wait(child)
  tree = Prism.parse(text).value
  said = given.new([tree], [], [], { "Page.load" => [] }).sent({ "a.rb" => text }).dig("a.rb", 1)
  names = said&.values&.flatten&.uniq
  word = names.nil? ? "open" : ((sent - names).empty? ? "ok  " : "MISS")
  puts "#{word} #{label.ljust(40)} ran #{sent.join(" ")}#{" said #{names.join(" ")}" if names}"
end
BODIES.each { |label, body| check.("body: #{label}", "class Page\n def self.load(rows, side)\n #{body}\n end\nend\nPage.load([1, 2], :first)\n") }
HEADS.each { |label, (head, calls)| check.("caller: #{label}", "class Page\n def self.load(#{head})\n rows.public_send(side)\n end\nend\n#{calls}\n") }
