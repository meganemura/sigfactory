# frozen_string_literal: true

# The class overrides the concern's method with a native alias. Its
# neighbor still calls the class method it got from the concern.
files = {}
rows = []
["class_methods do", "module ClassMethods"].product(
  ["singleton_class.alias_method :label, :name", "self.singleton_class.alias_method :label, :name",
   "class << self; alias_method :label, :name; end", "singleton_class.send(:alias_method, :label, :name)", "class << self; alias label name; end"],
  ["label", "self.label"]
).each_with_index do |(definition, change, read), i|
  files["app/models/held#{i}.rb"] = <<~RUBY
    module Held#{i}
      extend ActiveSupport::Concern
      #{definition}
        def label = 1
      end
    end
  RUBY
  [true, false].each do |copy|
    klass = copy ? "Named#{i}" : "Kept#{i}"
    files["app/models/#{klass.downcase}.rb"] = <<~RUBY
      class #{klass}
        include Held#{i}
        #{change if copy}
        def self.read_label = #{read}
      end
    RUBY
    rows << [klass, nil, copy ? klass.inspect : "1", "#{klass}.read_label"]
  end
end
SHOP = { "write" => files }.freeze
CASES = rows.freeze
