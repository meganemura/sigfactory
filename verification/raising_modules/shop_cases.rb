# frozen_string_literal: true

# A method of a module that raises where it has no value, and a way for a
# Thread, whose own `raise` returns nil, to run its body. One booted shop a
# form (`ONLY` picks one, `NAMES=1` lists them). `Boxed` is a class of the app
# that holds the module, so each form differs from the control by its file.
# [name, file, code, what runs the body on a thread, value]
ENDED = "Thread.new {}.tap(&:join)"
FORMS = [
  ["control", "app/models/nothing.rb", "class Nothing\nend\n", "Boxed.new.held(1)", '"a"'],
  ["a method taken off an object", "app/models/taken.rb", "class Taken\n  def self.run = Boxed.new.method(:held).unbind.bind(#{ENDED}).call\nend\n", "Taken.run", "nil"],
  ["a method taken off an object, bind_call", "app/models/taken.rb", "class Taken\n  def self.run = Boxed.new.method(:held).unbind.bind_call(#{ENDED})\nend\n", "Taken.run", "nil"],
  ["a method of an object defined on Thread", "config/initializers/taken.rb", "Rails.application.config.after_initialize { Thread.define_method(:held, Boxed.new.method(:held)) }\n", "#{ENDED}.held", "nil"],
  ["a module that a call gives", "lib/taken.rb", "class Thread\n  include Loud.itself\nend\n", "(load Rails.root.join('lib/taken.rb').to_s; #{ENDED}.held)", "nil"],
  ["a module in a list", "lib/taken.rb", "class Thread\n  MODULES = [Loud].freeze\n  include(*MODULES)\nend\n", "(load Rails.root.join('lib/taken.rb').to_s; #{ENDED}.held)", "nil"],
  ["each module of a list", "lib/taken.rb", "class Thread\n  [Loud].each { |mod| include mod }\nend\n", "(load Rails.root.join('lib/taken.rb').to_s; #{ENDED}.held)", "nil"],
  ["a module handed to a method of Thread", "lib/taken.rb", "class Thread\n  def self.take(mod) = include(mod)\n  take Loud\nend\n", "(load Rails.root.join('lib/taken.rb').to_s; #{ENDED}.held)", "nil"],
  ["Thread under another name", "app/models/taken.rb", "Taken = Thread\nclass Taken\n  include Loud\nend\n", "(Taken; #{ENDED}.held)", "nil"],
  ["Thread under another name, two files", "app/models/taken.rb", "class Taken::Part\n  Taken.class_eval { include Loud }\nend\n", "(Taken; #{ENDED}.held)", "nil", { "app/models/taken.rb" => "Taken = Thread\n", "app/models/taking.rb" => "class Taking\n  class ::Taken\n    include Loud\n  end\nend\n" }, "(Taking; #{ENDED}.held)"],
  ["Thread below a module of the app", "app/models/taken.rb", "module Taken\n  Thread = ::Thread\n  class Thread\n    include Loud\n  end\nend\n", "(Taken; #{ENDED}.held)", "nil"],
  ["a task file", "lib/tasks/taken.rake", "task(:taken) { Thread.include(Loud) }\n", "(Thread.include(Loud); #{ENDED}.held)", "nil"],
  ["a task file, in a class body", "lib/tasks/taken.rake", "task(:taken) { class Thread; include Loud; end }\n", "(Thread.include(Loud); #{ENDED}.held)", "nil"],
  ["a script with no ending", "bin/taken", "#!/usr/bin/env ruby\nrequire_relative '../config/environment'\nThread.include(Loud)\nThread.new {}.tap(&:join).held\n", "(Thread.include(Loud); #{ENDED}.held)", "nil"],
  ["a rackup file", "config.ru", "require_relative 'config/environment'\nThread.include(Loud)\nrun Rails.application\n", "(Thread.include(Loud); #{ENDED}.held)", "nil"],
  ["a template", "app/views/orders/taken.html.erb", "<%= Thread.new {}.tap(&:join).extend(Loud).held %>\n", "#{ENDED}.extend(Loud).held", "nil"],
  ["a file an initializer loads", "config/initializers/taken.rb", "Rails.application.config.after_initialize { load Rails.root.join('vendor/own/taken.rb') }\n", "#{ENDED}.held", "nil", { "vendor/own/taken.rb" => "Thread.include(Loud)\n" }],
  ["a class with none of Kernel's methods", "app/models/taken.rb", "class Taken\n  include Loud\n  private_instance_methods.each { |name| undef_method(name) unless name.match?(/\\A__|initialize|method_missing|respond_to/) }\n  def method_missing(*) = 3\nend\n", "Taken.new.held", "3"],
  ["a class with none of Kernel's methods, its own def", "app/models/taken.rb", "class Taken\n  def own(x = nil) = x ? 'a' : raise('no')\n  private_instance_methods.each { |name| undef_method(name) unless name.match?(/\\A__|initialize|method_missing|respond_to/) }\n  def method_missing(*) = 3\nend\n", "Taken.new.own", "3", {}, nil, "Taken#own"],
  ["a child of Thread made in place", "app/models/taken.rb", "class Taken\n  Made = Class.new(Thread) { include Loud }\nend\n", "Taken::Made.new {}.tap(&:join).held", "nil"],
  ["a child of an expression that gives Thread", "app/models/taken.rb", "class Taken < [Object, Thread].last\n  include Loud\nend\n", "Taken.new {}.tap(&:join).held", "nil"],
  ["a child of Thread in the test environment alone", "app/models/taken.rb", "class Taken < (Rails.env.test? ? Thread : Object)\n  include Loud\nend\n", "Taken.new {}.tap(&:join).held", "nil"],
  ["the same with a def of its own", "app/models/taken.rb", "class Taken < (Rails.env.test? ? Thread : Object)\n  def own(x = nil) = x ? 'a' : raise('no')\nend\n", "Taken.new {}.tap(&:join).own", "nil", {}, nil, "Taken#own"],
  ["a child of a Struct with the name", "app/models/taken.rb", "class Taken < Struct.new(*%w[ra fa].zip(%w[ise il]).map { (_1 + _2).to_sym })\n  include Loud\nend\n", "Taken.new(7).bare", "7", {}, nil, "Loud#bare"],
  ["the same with a def of its own, in a Struct", "app/models/taken.rb", "class Taken < Struct.new(*%w[ra fa].zip(%w[ise il]).map { (_1 + _2).to_sym })\n  def own(x = nil) = x ? 'a' : raise\nend\n", "Taken.new(7).own", "7", {}, nil, "Taken#own"],
  ["a list in a concern's block", "app/models/taken.rb", "module Taken\n  extend ActiveSupport::Concern\n  included { include(*[Loud]) }\nend\n", "(Thread.include(Taken); #{ENDED}.held)", "nil", { "lib/taken.rb" => "class Thread\n  include Taken\nend\n" }],
  ["a method of an object defined on Thread, in lib", "lib/taken.rb", "class Thread\n  define_method(:held, Boxed.new.method(:held))\nend\n", "#{ENDED}.held", "nil"],
  ["a method of an object defined under another name", "lib/taken.rb", "class Thread\n  define_method(:other, Boxed.new.method(:held))\nend\n", "#{ENDED}.other", "nil"],
  ["a method taken by public_method", "app/models/taken.rb", "class Taken\n  def self.run = Boxed.new.public_method(:held).unbind.bind_call(#{ENDED})\nend\n", "Taken.run", "nil"],
  ["each public method taken off", "app/models/taken.rb", "class Taken\n  def self.run\n    box = Boxed.new\n    (box.public_methods - Object.instance_methods).to_h { |name| [name, box.method(name).unbind] }.values_at(:held).first.bind_call(#{ENDED})\n  end\nend\n", "Taken.run", "nil"],
  ["each public method taken off, no name spelled", "app/models/taken.rb", "class Taken\n  def self.run\n    box = Boxed.new\n    (box.public_methods - Object.instance_methods).sort.map { |name| box.method(name).unbind }.last.bind_call(#{ENDED})\n  end\nend\n", "Taken.run", "nil"],
  ["a method above another", "app/models/taken.rb", "class Taken < Boxed\n  def held(x = nil) = super\n  def self.run = new.method(:held).super_method.unbind.bind_call(#{ENDED})\nend\n", "Taken.run", "nil"],
  ["a method of an object defined on one thread", "app/models/taken.rb", "class Taken\n  def self.run = #{ENDED}.tap { |t| t.define_singleton_method(:held, Boxed.new.method(:held)) }.held\nend\n", "Taken.run", "nil"],
  ["a weak reference to a thread", "app/models/taken.rb", "require 'weakref'\nclass Taken < WeakRef\n  include Loud\nend\n", "(t = #{ENDED}; Taken.new(t).held)", "nil"],
  ["a child of DelegateClass", "app/models/taken.rb", "require 'delegate'\nclass Taken < DelegateClass(Thread)\n  include Loud\nend\n", "(t = #{ENDED}; Taken.new(t).held)", "nil"]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/models/loud.rb" => "module Loud\n  def held(x = nil) = x ? \"a\" : raise(\"no\")\n  def bare(x = nil) = x ? \"a\" : raise\nend\n",
  "app/models/boxed.rb" => "class Boxed\n  include Loud\nend\n",
  FORM[1] => FORM[2],
  **(FORM[5] || {})
} }.freeze
CASES = [[FORM[0], nil, FORM[4], FORM[7] || "Loud#held"]].freeze
