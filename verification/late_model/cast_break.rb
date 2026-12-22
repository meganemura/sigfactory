require "test_helper"

class CastBreakTest < Minitest::Test
  def test_cast
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "app/forms/order_form.rb", <<~SRC)
        class OrderForm
          include ActiveModel::Model
          include ActiveModel::Attributes
          attribute :quantity, :integer
          class Parent
            def to_i
              yield
              1
            end
          end
          class Value < Parent
            def to_i = super { #{ENV.fetch("BODY", 'break "wrong"')} }
          end
        end
      SRC
      File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { _1.puts "\nSigfactory.active_model_type_attributes = true" }
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        puts OrderForm.new(quantity: OrderForm::Value.new).quantity.inspect
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      actual = out.lines.last.strip
      p actual
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      row = File.readlines(File.join(root, "sig/sigfactory/order_form.rbs")).grep(/def quantity:/).fetch(0)
      puts row
      assert_equal ENV.fetch("BODY", 'break "wrong"').start_with?("break") ? '"wrong"' : "1", actual
      assert_includes row, actual == "1" ? "-> ::Integer?" : "-> untyped"
    end
  end
end
