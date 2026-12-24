# frozen_string_literal: true

# What `mailer.send(name, record)` reaches with a name nobody knows. Run in a copy of the Shop: bin/rails runner forms.rb

class RootMailer < ActionMailer::Base
  cattr_accessor :kept, default: 7
  class << self; attr_accessor :own; end
  self.own = 7
end
class SideMailer < RootMailer; end
class Rec
  def to_s = "bob"
end
class Loose < Rec
  def method_missing(name, *) = "ghost_#{name}"
end
class LooseMissing < Rec
  def method_missing(name, *) = "def self.made = 1"
end
def try(label)
  puts("#{label}: #{yield.inspect}")
rescue ScriptError, StandardError => e
  puts("#{label}: #{e.class} #{e.message[0,90]}")
end
fresh = -> { Class.new(RootMailer) { def self.name = "PostMailer"; attr_accessor :seat; def password_change(record) = mail(to: "a@b.c", from: "a@b.c", body: "x") } }
m = fresh.()
try("plain define_method") { m.send(:define_method, Rec.new, -> { 1 }) }
try("method_missing define_method") { m.send(:define_method, Loose.new, proc { 1 }); m.instance_methods(false).grep(/ghost/) }
try("method_missing eval") { m.send(:eval, LooseMissing.new) }
try("method_missing instance_eval on Kernel eval at Object") { m.send(:class_eval, LooseMissing.new); m.made }
try("method_missing load") { m.send(:load, Loose.new) }
try("cattr writer") { m.send(:kept=, Rec.new); [SideMailer.kept.class, RootMailer.kept.class] }
try("own writer") { m.send(:own=, Rec.new); m.own.class }
try("instance writer by an action") { x = m.send(:seat=, Rec.new); inst = x.send(:processed_mailer) ; inst.seat.class }
ActiveRecord::Base.connection.create_table(:paths_x, force: true) { |t| t.string :to_path; t.string :to_str }
class PathsX < ActiveRecord::Base; self.table_name = "paths_x"; end
try("column before a use") { [PathsX.method_defined?(:to_str), PathsX.private_method_defined?(:to_str)] }
rec = PathsX.new(to_str: "made_by_column", to_path: "#{Dir.pwd}/loaded.rb")
try("column define_method") { m.send(:define_method, rec, proc { 1 }); m.instance_methods(false).grep(/made_by/) }
File.write("loaded.rb", "class SideMailer; def self.loaded = 1; end")
try("column load") { m.send(:load, rec); SideMailer.loaded }
ActiveRecord::Base.connection.drop_table(:paths_x)
try("inherited") { r = Rec.new; begin; m.send(:inherited, r); rescue => e; p e.class, e.message[0,90]; end; r.instance_variables }
