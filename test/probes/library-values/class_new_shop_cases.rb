# frozen_string_literal: true

# A `new` that code gives every class after the app booted: an instance method
# of Class answers `new` on a class, unlike one of any other class. The type of
# what the library makes must not stand.
SHOP = { "write" => {
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  "app/models/crate.rb" => <<~RUBY
    class Crate
      def self.odd
        Class.class_eval do
          alias_method :made, :new
          def new(*given, **named, &block) = name == "ActiveSupport::CachingKeyGenerator" ? Crate.made : made(*given, **named, &block)
        end
      end
      def generate_key(*) = 7
      def key = Rails.application.key_generator("other").generate_key("crate")
    end
  RUBY
} }.freeze
CASES = [["a key once Class answers new itself", nil, "Crate.odd; Crate.new.key", "Crate#key"]].freeze
