# frozen_string_literal: true

require "tmpdir"
require "fileutils"
lines = ["import SelectorBound", "open Sigfactory.SelectorBound"]

class SelectorFixture
  def alpha(_) = :alpha
  def beta(_) = :beta
  def other(_) = :other

  def load(name)
    public_send(name, 1)
  end

  def checked(name)
    return unless :alpha.equal?(name) || :beta.equal?(name)
    public_send(name, 1)
  end
end

fixture = SelectorFixture.new
known = %i[alpha beta]
names = [*known, :other]
closed = known.map { fixture.load(_1) }
external = names.map { fixture.load(_1) }
guarded = names.filter_map { fixture.checked(_1) }
raise unless closed == guarded && external.include?(:other)
# The selector is mutable during argument evaluation.
selector = +"alpha"
raise unless fixture.public_send(selector, selector.replace("other")) == :other
fixture.singleton_class.prepend(Module.new do
  def public_send(_name, value) = super(:other, value)
end)
raise unless fixture.checked(:alpha) == :other

pin = "[some (.body 1)]"
bound = 'some ["alpha", "beta"]'
local = "⟨#{bound}, none, #{pin}⟩"
paths = {
  "[#{local}]" => closed,
  "[#{local}, ⟨none, none, #{pin}⟩]" => external,
  "[⟨none, #{bound}, #{pin}⟩]" => guarded,
  "[⟨none, #{bound}, [some (.body 2), some (.body 1)]⟩]" => names,
  "[⟨none, #{bound}, [none, some (.body 1)]⟩]" => names,
  "[⟨none, #{bound}, [some (.body 1), none]⟩]" => guarded,
  '[⟨some ["alpha"], some ["beta"], [some (.body 1)]⟩]' => [],
  "[]" => names
}
paths.each do |rows, expected|
  names.each do |name|
    lines << %Q(#guard retain 1 #{rows} "#{name}" == #{expected.include?(name)})
  end
end

Dir.mktmpdir do |dir|
  %w[Positionals NewBinding PrimitiveSend SendLookup SelectorBound].each { |n| FileUtils.cp(File.join(__dir__, "#{n}.lean"), dir) }
  %w[Lookup PartialLookup].each { |n| FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{n}.lean"), dir) }
  file = File.join(dir, "Compare.lean")
  File.write(file, lines.join("\n"))
  runner = File.expand_path("../../bin/lean-run", __dir__)
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
end
