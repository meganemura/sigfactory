# frozen_string_literal: true

# A send of a computed name that hands on the record itself first, as
# Devise's `devise_mailer.send(notification, self, *args)` does. No method
# that defines others takes a record for a name.

ORDER = "module ActiveRecord\n  class Base\n  end\nend\nclass Order\n  def title = \"a\"\nend\n"
GO = "  def go(on, name, *args) = on.send(name, self, *args)\nend\n"
RUN = "User.new.go(Order, :attr_writer, :title) rescue 0\n"
CASES = {
  "a record" => "class User < ActiveRecord::Base\n#{GO}#{RUN}",
  "below the app's own record" => "class AppRecord < ActiveRecord::Base\nend\nclass User < AppRecord\n#{GO}#{RUN}",
  "to_s of another class" => "class Kit\n  def to_s = \"title\"\nend\nclass User < ActiveRecord::Base\n#{GO}#{RUN}",
  "a string of its own" => "class User < String\n#{GO}User.new(\"title\").go(Order, :attr_accessor)\n",
  "a record that Ruby makes a string of" => "class User < ActiveRecord::Base\n  def to_str = \"title\"\n#{GO}User.new.go(Order, :attr_accessor)\n",
  "a record that answers any name" => "class User < ActiveRecord::Base\n  def method_missing(name, *) = name.end_with?(\"_str\") ? \"title\" : super\n  def respond_to_missing?(name, all) = name.end_with?(\"_str\")\n#{GO}User.new.go(Order, :attr_accessor)\n",
  "a macro that makes a string of it" => "class Order\n  def self.field(name) = define_method(name.to_s) { 1 }\nend\nclass User < ActiveRecord::Base\n  def to_s = \"title\"\n#{GO}User.new.go(Order, :field)\n",
  "its name from a module" => "class Order\n  def self.field(name) = define_method(name.to_s) { 1 }\nend\nmodule Named\n  def to_s = \"title\"\nend\nclass User < ActiveRecord::Base\n  include Named\n#{GO}User.new.go(Order, :field)\n",
  "the class itself" => "class User < ActiveRecord::Base\n  def self.to_str = \"title\"\n  def self.go(on, name) = on.send(name, self)\nend\nUser.go(Order, :attr_accessor)\n",
  "with a block" => "class User < ActiveRecord::Base\n  def go(on, name, &kept) = on.send(name, self, &kept)\nend\nUser.new.go(Order, :class_exec) { |_| define_method(\"ti\" + \"tle\") { 1 } }\n"
}.map { |name, text| [name, ORDER + text, "Order.new.title", "Order#title"] }.freeze
