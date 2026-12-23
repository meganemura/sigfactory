require "test_helper"

class CastCodeTest < Minitest::Test
  def test_cast
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      form = ENV.fetch("FORM", "escaped")
      name = {"literal"=>":to_i", "escaped"=>':"to_\x69"', "concat"=>":to_i"}.fetch(form)
      decl = case form
      when "escaped" then "class_eval 'alias_method #{name}, :replacement'"
      when "literal" then "class_eval 'alias_method :to_i, :replacement'"
      else 'alias_method "to_" + "i", :replacement'
      end
      Probe.write(root, "app/models/cast_source.rb", <<~SRC)
        class CastSource
          def replacement = "wrong"
          #{decl}
        end
      SRC
      Probe.write(root, "app/forms/order_form.rb", <<~SRC)
        class OrderForm
          include ActiveModel::Model
          include ActiveModel::Attributes
          attribute :quantity, :integer
          class Value < CastSource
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
      assert_equal '"wrong"', actual
      assert_includes row, "-> untyped"
    end
  end
end
