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

def lower(n)
  return "install" if node(INSTALL) === n
  return "hide" if node(HIDE) === n
  return "(.branch hide .skip)" if node("#{HIDE} if #{TEST}") === n
  nil
end

lines = ["import ConditionalEdits", "open Sigfactory.ConditionalEdits Sigfactory.DelegateWindow",
  "def start : Sigfactory.ReflectionEdit.State := ⟨1, [.body true 1], [.body 3]⟩",
  "def install : Tree := .write (.handlers [.body 4])",
  "def hide : Tree := .write (.lookup [.body false 1])",
  "def testHandler : Test := fun hs => Lookup.resolve hs == some 4"]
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
raise if lower(node("#{HIDE} unless #{TEST}")) || lower(node("private :other"))
SelectorReplay.verify(lines)
p counts
