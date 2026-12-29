# frozen_string_literal: true

# Direct definition in class_methods makes a class method. The definition
# inside add_print makes an instance method on each class that calls it.
SHOP = {
  "write" => {
    "app/models/printed.rb" => <<~RUBY,
      module Printed
        extend ActiveSupport::Concern
        class_methods do
          define_method(:direct) { note }
          def add_print
            define_method(:indirect) { note }
            define_method(:common) { title }
          end
          define_method(:caption) { heading }
          def add_extra(name)
            define_method(name) { note }
          end
        end
      end
    RUBY
    "app/models/label.rb" => <<~RUBY,
      class Label
        include Printed
        add_print
        add_extra(:extra)
        def note = "ok"
        def self.heading = "caption"
        def title = "label"
      end
    RUBY
    "app/models/slip.rb" => <<~RUBY
      class Slip
        include Printed
        add_print
        def self.heading = "caption"
        def title = "slip"
      end
    RUBY
  }
}.freeze
CASES = [
  ["Only Label answers note", "Label.new.indirect", '"ok"', "Label#note"],
  ["Both answer title", "Slip.new.common", '"slip"', "Slip#title"]
].freeze
