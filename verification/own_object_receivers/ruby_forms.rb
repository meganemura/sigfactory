# frozen_string_literal: true

# Runs each form of rule_forms.rb in a Ruby process of its own and prints
# what the two readers give afterwards. `Rails` is a stand-in with the same
# public writer, since the forms use nothing else of it; Time is Ruby's,
# with Active Support's zone_default. It needs the activesupport gem:
#
#   ruby PATH/ruby_forms.rb
require "rbconfig"; require "tmpdir"
HEAD = <<~RUBY
  require "active_support"
  require "active_support/core_ext"
  require "forwardable"; require "yaml"
  module Rails
    class << self; attr_accessor :application; end
    self.application = :the_app
  end
  Time.zone_default = Time.find_zone!("UTC")
RUBY
FORMS = {
  "control" => "1",
  "T1 self.class in a method on Object" => %q{class Object
  def set_on_class(name, value) = self.class.public_send("#{name}=", value)
end
Time.now.set_on_class("zone_" + "default", nil)},
  "T1b bare class in a top-level def" => %q{def set_on_class(name, value) = self.class.public_send("#{name}=", value)
Time.now.send(:set_on_class, "zone_" + "default", nil)},
  "T2a then(&:class)" => %q{Time.now.then(&:class).public_send("zone_" + "default=", nil)},
  "T2b public_send(:class)" => %q{Time.now.public_send(:class).public_send("zone_" + "default=", nil)},
  "T2c map(&:class)" => %q{[Time.now].map(&:class).first.public_send("zone_" + "default=", nil)},
  "T2d try(:class)" => %q{Time.now.try(:class).public_send("zone_" + "default=", nil)},
  "T3 Marshal.load" => %q{Marshal.load("\x04\bc\tTime").public_send("zone_" + "default=", nil)},
  "T3 Marshal.load of a module" => %q{Marshal.load("\x04\bm\nRails").public_send("applica" + "tion=", nil)},
  "T4 code string handed to def_delegator" => %q{class Tool
  extend Forwardable
  def_delegator "Rails.itself", :public_send, :on_rails
end
Tool.new.on_rails("applica" + "tion=", nil)},
  "T4b delegate to: string" => %q{class Tool
  delegate :public_send, to: "Rails.itself", prefix: :rails
end
Tool.new.rails_public_send("applica" + "tion=", nil)},
  "T5 const_missing on Module, reached by a path" => %q{class Module
  def const_missing(name) = name == :Reset ? public_send("applica" + "tion=", nil) : super
end
Rails::Reset},
  "T7 YAML class tag" => %q{YAML.unsafe_load("--- !ruby/class 'Time'\n").public_send("zone_" + "default=", nil)},
}
FORMS.each do |label, text|
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, "main.rb"), HEAD + text + "\nputs \"=> Time.zone \#{Time.zone.inspect[0, 40]}, Rails.application \#{Rails.application.inspect}\"\n")
    out = IO.popen([RbConfig.ruby, "-W0", "main.rb", chdir: dir, err: [:child, :out]], &:read)
    puts "#{label}: #{out.lines.last.to_s.strip}"
  end
end
