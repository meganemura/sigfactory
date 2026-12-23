require "test_helper"

class CastAliasTest < Minitest::Test
  def test_cast
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      form = ENV.fetch("FORM", "integer")
      Probe.write(root, "app/forms/order_form.rb", <<~SRC)
        class OrderForm
          include ActiveModel::Model
          include ActiveModel::Attributes
          attribute :quantity, :integer
          class Value
            def replacement(*) = "wrong"
            #{{"integer"=>"alias Integer replacement","raise"=>"alias raise replacement","control"=>""}.fetch(form)}
            def to_i = #{form == "raise" ? "raise" : "Integer(1)"}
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
      assert_equal form == "control" ? "1" : '"wrong"', actual
      assert_includes row, actual == "1" ? "-> ::Integer?" : "-> untyped"
    end
  end
end
