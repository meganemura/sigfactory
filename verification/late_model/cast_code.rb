require "test_helper"

class CastCodeTest < Minitest::Test
  def test_cast
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      form = ENV.fetch("FORM", "escaped")
      enabled = ENV.fetch("ATTRIBUTES", "1") == "1"
      string = form.start_with?("string_")
      decl = case form
      when "string_operator" then "def `(command) = 42\n  def to_s = `true`"
      when "string_explicit" then "def to_s = 42"
      when "string_control" then 'def to_s = "ok"'
      when "escaped" then %q{class_eval 'alias_method :"to_\x69", :replacement'}
      when "literal" then "class_eval 'alias_method :to_i, :replacement'"
      when "concat" then 'alias_method "to_" + "i", :replacement'
      when "sent" then %q{op = :alias_method; send(op, "to_" + "i", :replacement)}
      when "bound" then %q{maker = method("alias_" + "method"); maker.call("to_" + "i", :replacement)}
      when "direct_send" then %q{send(:alias_method, "to_" + "i", :replacement)}
      when "raise_concat" then %q{class_attribute ("ra"+"ise").to_sym, default: "wrong"; def to_i = raise}
      when "raise_literal" then %q{class_attribute :raise, default: "wrong"; def to_i = raise}
      when "raise_alias" then %q{alias_method ("ra"+"ise").to_sym, :replacement; def to_i = raise}
      when "cfg" then %q{include ActiveSupport::Configurable; config_accessor ("to_" + "i").to_sym, default: "wrong"}
      when "classattr" then %q{class_attribute ("to_" + "i").to_sym, default: "wrong"}
      when "static" then %q{class_attribute :to_i, default: "wrong"}
      when "options" then %q{def to_i; opts = ActiveSupport::OrderedOptions.new; opts.to_i = "wrong"; opts.to_i; end}
      when "options_key" then %q{def to_i; opts = ActiveSupport::OrderedOptions.new; opts[:to_i] = "wrong"; opts.to_i; end}
      when "control" then "def to_i = 1"
      else raise ArgumentError, form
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
          attribute :quantity, :#{string ? "string" : "integer"}
          class Value < CastSource
          end
        end
      SRC
      File.open(File.join(root, Sigfactory::Init::CONFIG), "a") { _1.puts "\nSigfactory.active_model_type_attributes = true" } if enabled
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
      control = string ? "string_control" : "control"
      correct = string ? '"ok"' : "1"
      wrong = string ? "42" : '"wrong"'
      expected = string ? "::String?" : "::Integer?"
      assert_equal form == control ? correct : wrong, actual
      assert_includes row, enabled && form == control ? "-> #{expected}" : "-> untyped"
    end
  end
end
