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
  return "(.branch localHandler hide .skip)" if node("#{HIDE} if #{TEST}") === n
  nil
end

lines = ["import ConditionalEdits", "open Sigfactory.ConditionalEdits Sigfactory.DelegateWindow",
  "def start : Sigfactory.ReflectionEdit.State := ⟨1, [.body true 1], [.body 3]⟩",
  "def install : Program := .write (.handlers [.body 4])",
  "def hide : Program := .write (.lookup [.body false 1])",
  "def localHandler (s : Sigfactory.ReflectionEdit.State) := Lookup.resolve s.fallbackSlots == some 4"]
base = Class.new do
  def sf_probe = 1
  private def method_missing(name, *) = 3
end
counts = Hash.new(0)
[INSTALL, HIDE, "#{HIDE} if #{TEST}"].repeated_permutation(2) do |pair|
  obj = base.new
  values = pair.map do |src|
    obj.singleton_class.class_eval(src)
    obj.public_send(:sf_probe)
  end
  a, b = pair.map { lower(node(_1)) || raise(_1) }
  program = "(.seq #{a} #{b})"
  stable = values.all?(1)
  counts[stable] += 1
  lines << "#guard check start (log start #{program}) == #{stable}"
  lines << "#guard ((effects #{program}).all (safe start)) == #{pair.all?(INSTALL)}"
end
raise if lower(node("#{HIDE} unless #{TEST}")) || lower(node("private :other"))
SelectorReplay.verify(lines)
p counts
