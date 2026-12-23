# frozen_string_literal: true

require "test_helper"

# The attributes of a form object in a booted app, off and on.
class FormAttributesShopTest < Minitest::Test
  FORM = <<~RUBY
    class OrderForm
      include ActiveModel::Model
      include ActiveModel::Attributes

      attribute :quantity, :integer
      attribute :price, :decimal
      attribute :due_on, :date
      attribute :label, :string

      def twice = quantity ? quantity * 2 : 0
      def shout = label.upcase
      def fill(value)
        self.quantity = "3"
        self.price = 1.5
        self.price = value
        self.quantity = Date.today
      end
    end
  RUBY

  def test_the_types_of_a_forms_attributes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/forms/order_form.rb", FORM)
      Probe.write(dir, "script/relabel.rb", "OrderForm.attribute(:label, :date)\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      off = File.read(File.join(dir, "sig/sigfactory/order_form.rbs"))
      assert_includes off, "def quantity: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped"

      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.active_model_type_attributes = true\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "check", "app/forms/order_form.rb")
      assert_equal 1, status, out + err
      written = File.read(File.join(dir, "sig/sigfactory/order_form.rbs"))
      assert_includes written, "%a{pure} def quantity: () -> ::Integer?"
      assert_includes written, "def quantity=: (::_ToI | bool | nil) -> untyped"
      assert_includes written, "%a{pure} def price: () -> ::BigDecimal?"
      assert_includes written, "def price=: (::Numeric | ::String | ::Sigfactory::_ToDecimal | bool | nil) -> untyped"
      assert_includes written, "def label: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped"
      assert_equal ["app/forms/order_form.rb:16:20"], out.scan(/^app\S+:\d+:\d+/), out
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "OrderForm due_on: Date gives back a value it does not know"
      assert_includes out, "OrderForm label: script/relabel.rb:1 may give the attribute another reader, type, or value after the boot"
      _, out, = Shop.sigfactory(dir, "assumed")
      assert_includes out, "OrderForm#quantity: whatever reaches new, assign_attributes, attributes=, or a writer of a form class converts as Ruby's own classes do"
      refute_includes out, "OrderForm#label"
    end
  end
end
