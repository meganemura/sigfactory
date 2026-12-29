# frozen_string_literal: true

require "minitest/autorun"
require_relative "mail"

class MailTest < Minitest::Test
  SOURCE = <<~'RUBY'
    class ShopMailer < ApplicationMailer
      def order(customer)
        @customer = customer
        mail to: customer.email_address, subject: "Your order"
      end
    end
  RUBY

  def check(source)
    MailRoute.checked?(source, "ShopMailer", "order", "@customer")
  end

  def test_excludes_alternate_forms
    assert check(SOURCE)
    [
      ["customer.email_address", "customer&.email_address"],
      ["customer.email_address", "other.email_address"],
      ["@customer = customer", "@customer = other"],
      ["mail to:", "@customer = nil; mail to:"],
      ["mail to:", "render; mail to:"],
      ["mail to:", "mail template_name: :other, to:"],
      ["Your order", '#{@customer = nil}'],
      ["Your order", '#{send(:change)}']
    ].each { |a, b| refute check(SOURCE.sub(a) { b }), b }
  end

  def test_an_intervening_callback_invalidates_narrowing
    shop = Class.new do
      def mail(to:, subject:)
        @customer = nil
        @customer
      end

      def order(customer)
        @customer = customer
        mail to: customer.email_address, subject: "Your order"
      end
    end.new
    customer = Struct.new(:email_address).new("shop@example.invalid")
    assert_nil shop.order(customer)
    assert_raises(NoMethodError) { shop.order(nil) }
  end
end
