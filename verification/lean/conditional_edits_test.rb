# frozen_string_literal: true

require "prism"
require_relative "selector_replay"

# These templates have meaning only for the class hierarchy below.
def node(src)
  parsed = Prism.parse(src)
  raise unless parsed.success? && parsed.value.statements.body.one?
  parsed.value.statements.body.first
end

INSTALL = "def method_missing(name, *) = 4"
HIDE = "private :sf_probe"
TEST = "instance_methods(false).include?(:method_missing)"

ENSURE_HANDLER = "unless #{TEST}; #{INSTALL}; end"
HIDE_ABSENT = "#{HIDE} unless #{TEST}"
CLEAR = "remove_method :method_missing if #{TEST}"

def lower(n)
  return "(.branch .skip install)" if node(ENSURE_HANDLER) === n
  return "(.branch .skip hide)" if node(HIDE_ABSENT) === n
  return "(.branch clearHandler .skip)" if node(CLEAR) === n
  return "install" if node(INSTALL) === n
  return "hide" if node(HIDE) === n
  return "(.branch hide .skip)" if node("#{HIDE} if #{TEST}") === n
  nil
end

lines = ["import HandlerMembership", "open Sigfactory.ConditionalEdits Sigfactory.DelegateWindow",
  "def start : Sigfactory.ReflectionEdit.State := ⟨1, [.body true 1], [.miss, .body 3]⟩",
  "def install : Tree := .write (.handlers [.body 4, .body 3])",
  "def clearHandler : Tree := .write (.handlers [.miss, .body 3])",
  "def hide : Tree := .write (.lookup [.body false 1])",
  "def testHandler : Test := Sigfactory.HandlerMembership.localBody"]
base = Class.new do
  def sf_probe = 1
  private def method_missing(name, *) = 3
end
counts = Hash.new(0)
forms = [INSTALL, HIDE, "#{HIDE} if #{TEST}"]
[2, 3].flat_map { forms.repeated_permutation(_1).to_a }.each do |pair|
  obj = base.new
  values = pair.map do |src|
    obj.singleton_class.class_eval(src)
    obj.public_send(:sf_probe)
  end
  steps = pair.map { lower(node(_1)) || raise(_1) }
  program = steps.reduce { |a, b| "(.seq #{a} #{b})" }
  stable = values.all?(1)
  counts[[pair.size, stable]] += 1
  lines << "#guard (effects (analyze testHandler (some false) #{program}).1).all (safe start) == #{stable}"
  lines << "#guard (effects (analyze testHandler none #{program}).1).all (safe start) == #{pair.all?(INSTALL)}"
  lines << "#guard check start (log start (compile testHandler #{program})) == #{stable}"
  lines << "#guard ((effects (compile testHandler #{program})).all (safe start)) == #{pair.all?(INSTALL)}"
end
# Check both possible initial facts. Agreement on one input is insufficient.
[ENSURE_HANDLER, CLEAR, "nil"].product([HIDE_ABSENT, "#{HIDE} if #{TEST}"]).each do |first, second|
  results = [false, true].map do |present|
    obj = base.new
    sc = obj.singleton_class
    sc.class_eval(INSTALL) if present
    sc.class_eval(first)
    sc.class_eval(second)
    obj.public_send(:sf_probe) == 1
  end
  x = first == "nil" ? ".skip" : lower(node(first)) || raise
  y = lower(node(second)) || raise
  lines << "#guard (effects (analyze testHandler none (.seq #{x} #{y})).1).all (safe start) == #{results.all?}"
  lines << "#guard (effects (analyze testHandler none (.seq #{x} #{y})).1).all (safe { start with fallbackSlots := [.body 4, .body 3] }) == #{results.all?}"
end
raise if lower(node("#{HIDE} unless other?")) || lower(node("private :other"))
SelectorReplay.verify(lines)
p counts
