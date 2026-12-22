# frozen_string_literal: true

# Asks a candidate that keeps the types of Rails.application, Time.zone and
# Time.current (a module HeldObject with path(texts, name), nil where the
# types are kept) about one form at a time. Each form runs a writer of the
# module by a name no text spells, with no mention of the module that the
# candidate counts. ruby_forms.rb runs the same texts in Ruby. Run it from
# a checkout that has the candidate:
#
#   bundle exec ruby -Ilib PATH/rule_forms.rb
require "sigfactory/held_object"
H = Sigfactory::HeldObject
BASE = { "app/models/a.rb" => "class A\n  def now = Time.current\n  def app = Rails.application\n  def at = Time.now\nend\n" }
def t(label, name, text, more = {})
  path = H.path(BASE.merge("lib/form.rb" => text).merge(more), name)
  puts "#{path ? "none" : "KEPT"}  #{name}: #{label}"
end
t "control, nothing hidden", "Time", "x = 1\n"
t "control, .class then a computed send", "Time", %q{Time.now.class.public_send("zone_" + "default=", nil)}
t "control, a computed send alone", "Time", %q{User.first.public_send("na" + "me=", nil)}
t "T1 self.class in a method on Object", "Time", %q{class Object
  def set_on_class(name, value) = self.class.public_send("#{name}=", value)
end
Time.now.set_on_class("zone_" + "default", nil)}
t "T1b bare class in a top-level def", "Time", %q{def set_on_class(name, value) = self.class.public_send("#{name}=", value)
Time.now.send(:set_on_class, "zone_" + "default", nil)}
t "T2a then(&:class)", "Time", %q{Time.now.then(&:class).public_send("zone_" + "default=", nil)}
t "T2b public_send(:class)", "Time", %q{Time.now.public_send(:class).public_send("zone_" + "default=", nil)}
t "T2c map(&:class)", "Time", %q{[Time.now].map(&:class).first.public_send("zone_" + "default=", nil)}
t "T2d try(:class)", "Time", %q{Time.now.try(:class).public_send("zone_" + "default=", nil)}
t "T3 Marshal.load", "Time", %q{Marshal.load("\x04\bc\tTime").public_send("zone_" + "default=", nil)}
t "T3 Marshal.load of a module", "Rails", %q{Marshal.load("\x04\bm\nRails").public_send("applica" + "tion=", nil)}
t "T3b Marshal.load of a file", "Rails", %q{Marshal.load(File.binread("tmp/dump")).public_send("applica" + "tion=", nil)}
t "T4 code string handed to def_delegator", "Rails", %q{require "forwardable"
class Tool
  extend Forwardable
  def_delegator "Rails.itself", :public_send, :on_rails
end
Tool.new.on_rails("applica" + "tion=", nil)}
t "T4b delegate to: string", "Rails", %q{class Tool
  delegate :public_send, to: "Rails.itself", prefix: :rails
end
Tool.new.rails_public_send("applica" + "tion=", nil)}
t "T5 const_missing on Module, reached by a path", "Rails", %q{class Module
  def const_missing(name) = name == :Reset ? public_send("applica" + "tion=", nil) : super
end
Rails::Reset}
t "T7 YAML class tag", "Time", %q{YAML.unsafe_load("--- !ruby/class 'Time'\n").public_send("zone_" + "default=", nil)}
