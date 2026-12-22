# frozen_string_literal: true

# What `GivenBlocks#explains?` answers for a refusal of a def's own block,
# beside what Ruby does when the same text runs. The rule drops the refusal
# where every call of the method that the texts show gives a block. A row
# marked MISS is a text where it does, and Ruby runs the method with no block
# (Mutex#synchronize then raises ThreadError). Each such text calls the
# method in a way the proof in verification/lean/ShownCallers.lean asks a
# rule to close: by a name the text computes, in code that is a string, at a
# site that is no call node, or with a block that a call computes.
#
# The signatures are taken to name none of the methods here. Which names a
# library calls by itself, such as a job's `perform`, is the question the
# rule leaves to them, and no text here asks it.
#
# Run from a checkout that has the rule:
#   bundle exec ruby -Ilib PATH/given_blocks_forms.rb
require "prism"
require "open3"
require "rbconfig"
require "sigfactory/given_blocks"

HEAD = <<~RUBY
  $ran = []
  class Lock
    def initialize = @mutex = Mutex.new

    def keep(&block)
      $ran << (block ? :block : :none)
      @mutex.synchronize(&block)
    end
  end
  def work = 1
  %s
  (Lock.new.keep { 1 }) rescue $ran << :raised
RUBY

FORMS = {
  "control" => "",
  "control: a method object as the block" => "Lock.new.keep(&method(:work))",
  "control: a call with no block" => "Lock.new.keep rescue nil",
  "control: the name as a symbol" => "[Lock.new].each(&:keep) rescue nil",
  "a name put together, public_send" => 'Lock.new.public_send("ke" + "ep") rescue nil',
  "a name put together, method(...).call" => 'Lock.new.method("ke" + "ep").call rescue nil',
  "a name put together, as a block" => '[Lock.new].each(&("ke" + "ep").to_sym) rescue nil',
  "a name put together, alias_method" => %(Lock.alias_method("ke" + "pt", "ke" + "ep")\nLock.new.kept rescue nil),
  "code in a string, whole name inside" => 'eval("Lock.new.keep") rescue nil',
  "code in a string, instance_eval" => 'Lock.new.instance_eval("keep()") rescue nil',
  "code in a string, a def made by class_eval" => %(Lock.class_eval("def again = keep")\nLock.new.again rescue nil),
  "a read by an operator write" => %(class Lock; def keep=(value); end; end\nlock = Lock.new\n(lock.keep ||= 1) rescue nil),
  "super that hands no block on" => %(class Child < Lock; define_method(:keep) { super() }; end\nChild.new.keep { 1 } rescue nil),
  "super with the block taken away" => %(class Child < Lock; def keep(&block) = super(&nil); end\nChild.new.keep { 1 } rescue nil),
  "method is the app's own" => %(def method(name) = nil\nLock.new.keep(&method(:work)) rescue nil),
  "lambda is the app's own" => %(def lambda = nil\nLock.new.keep(&lambda) rescue nil),
  "the block's local written by its name" => %(class Lock; def keep(&block) = (binding.local_variable_set(:block, nil); $ran << (block ? :block : :none); @mutex.synchronize(&block)); end)
}.freeze

Refusal = Struct.new(:id, :message, :path, :line, :column)

FORMS.each do |label, form|
  text = format(HEAD, form)
  # The refusal asked about is the one in the last def of the name that hands
  # its own block on, since that def answers where two are written.
  places = []
  walk = lambda do |node, inside|
    inside = node.name == :keep if node.is_a?(Prism::DefNode)
    places << node if inside && node.is_a?(Prism::BlockArgumentNode) && node.expression.is_a?(Prism::LocalVariableReadNode)
    node.compact_child_nodes.each { walk.call(_1, inside) }
  end
  walk.call(Prism.parse(text).value, false)
  at = places.last.location
  refusal = Refusal.new(Sigfactory::GivenBlocks::ID, "#{Sigfactory::GivenBlocks::REFUSED}`{ () -> untyped }`", "lock.rb", at.start_line, at.start_column)
  answer = Sigfactory::GivenBlocks.new({ "lock.rb" => text }, {}, ->(_name) { false }).explains?(refusal)
  out, err, = Open3.capture3(RbConfig.ruby, "-W0", "-e", "#{text}\nputs $ran.inspect")
  ran = out.lines.last.to_s.strip
  ran = "raised: #{err.lines.first.to_s.strip[0, 60]}" if ran.empty?
  verdict = if !answer then "none"
            elsif ran.match?(/:none|:raised/) then "MISS"
            else "ok"
            end
  puts format("%-5s %-45s rule %-6s ruby %s", verdict, label, answer, ran)
end
