# frozen_string_literal: true

# The name of new under a key that names actions, as `only: :new`, opens no
# initialize by itself. The method that takes the value and calls by it does,
# since the name of its call is computed. "actions" is a control.
Q = "class A\n  def initialize(v) = @v = v\n  def v = @v\nend\nclass Z\n  def one = A.new(1)\nend\n"
f = ->(n, code, run) { [n, "#{Q}#{code}\n", run, "A#v"] }
CASES = [
  f.("K0 control", "", "A.new(1).v"),
  f.("actions", "class K\n  def self.pick(...) = nil\n  pick :load, only: %i[new create]\n  def go(state) = state == \"new\"\nend", "A.new(1).v"),
  f.("a set of the class", "def go = (Z.new.one; [\"s\"].to_set(A))", "A.new([\"s\"].to_enum).v"),
  f.("K1 method", "def pick(only:) = A.method(only).call(\"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K2 public_send", "def pick(only:) = A.public_send(only, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K3 send", "def pick(only:) = A.send(only, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K4 map", "def pick(only:) = [\"s\"].map(&A.method(only))\ndef go = pick(only: :new)", "go.first.v"),
  f.("K6 to_proc", "def pick(only:) = only.to_proc.call(A, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K7 inject", "def pick(only:) = [A, \"s\"].inject(only)\ndef go = pick(only: :new)", "go.v"),
  f.("K9 public_method", "def pick(only:) = A.public_method(only).(\"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K10 on any object", "def pick(c, only:) = c.public_send(only, \"s\")\ndef go = pick(A, only: :new)", "go.v"),
  f.("K11 alias_method", "def pick(only:) = A.singleton_class.send(:alias_method, :made, only)\ndef go = (pick(only: :new); A.made(\"s\"))", "go.v"),
  f.("K12 instance_method", "def pick(only:) = Class.instance_method(only).bind_call(A, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K13 with try", "class Object\n  def try(n, *a) = public_send(n, *a)\nend\ndef pick(only:) = A.try(only, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("K14 define_method", "def pick(only:) = A.singleton_class.define_method(:made, &A.method(only))\ndef go = (pick(only: :new); A.made(\"s\"))", "go.v"),
  f.("K15 const send", "def pick(only:) = Object.const_get(:A).public_send(only, \"s\")\ndef go = pick(only: :new)", "go.v"),
  f.("a render that is an alias of a send", "class A\n  class << self\n    alias render public_send\n    def odd = render(:new, \"s\")\n  end\nend", "A.odd.v"),
  f.("a render that a delegator makes a send", "require \"forwardable\"\nclass D\n  extend Forwardable\n  def a = A\n  def_delegator :a, :public_send, :render\n  def odd = render(:new, \"s\")\nend", "D.new.odd.v"),
]
