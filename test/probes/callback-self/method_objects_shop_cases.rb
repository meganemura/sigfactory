# frozen_string_literal: true

# A method object of a module's method runs it on an object that does not have
# the module. In the form of bin/probe.
FORMS = {
  "in its module (right)" => [nil, "module PartAHelper; end; Object.new.extend(PartAHelper)"],
  "by public_method" => ["new.public_method(:hand_b)", "class LowB; end; LowB.new"],
}.freeze
names = ("a".."z").first(FORMS.size)
SHOP = { "write" => names.zip(FORMS.values).flat_map do |name, (object, _)|
  up = name.upcase
  files = [["app/models/reader#{name}.rb", "class Reader#{name}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n"], ["app/helpers/part_#{name}_helper.rb", "module Part#{up}Helper\n  def hand_#{name} = Reader#{name}.new(self)\nend\n"]]
  next files unless object

  files << ["app/models/low#{name}.rb", "class Low#{name}\nend\n"]
  files << ["app/models/taker#{name}.rb", "class Taker#{name}\n  include Part#{up}Helper\n  def self.lend(other) = other.define_method(:lent, #{object})\nend\nTaker#{name}.lend(Low#{name})\n"]
end.to_h }.freeze
CASES = names.zip(FORMS).map { |name, (form, (_, value))| [form, nil, value.gsub(/(Low|Reader)#{name.upcase}/) { "#{$1}#{name}" }, "Reader#{name}#initialize(item)"] }.freeze
