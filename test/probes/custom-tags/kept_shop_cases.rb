# An element that HTML does not name is a buffer, as `tag.div` is. A name
# that every object answers, or that the builder has a method of, is no
# element, and reads as what that method gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/mailers/parts_mailer.rb" => "class PartsMailer < ActionMailer::Base\n  helper PartsHelper\nend\n",
    "app/helpers/parts_helper.rb" => <<~RUBY
      module PartsHelper
        def price_list = tag.price_list("a", id: 1)

        def with_block = tag.order_part { "b" }

        def spread(**options) = tag.price_list(**options)

        def private_name = tag.format

        def of_every_object = tag.hash

        def of_the_builder = tag.attributes({ id: 1 })
      end
    RUBY
  }
}.freeze
CASES = [
  ["content", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#price_list"],
  ["block", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#with_block"],
  ["options", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#spread"],
  ["private in Kernel", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#private_name"],
  ["every object", nil, "7", "PartsHelper#of_every_object"],
  ["the builder's own", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "PartsHelper#of_the_builder"]
].freeze
