# Run from target with INFER=1 bundle exec ruby -Itest PATH. Shop smoke test for missing observed classes, not a general subtype check.
require "test_helper"
class InheritedDecimalTest < Minitest::Test
  def test_child
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root,"config/sigfactory.rb"),"a"){ _1.puts "\nSigfactory.infer_types = true" } if ENV["INFER"]
      Probe.write(root,"app/models/price.rb", <<~SRC)
        class Price < ApplicationRecord
          self.table_name = "orders"
          attribute :fee, :decimal, scale: 0
          def shown = fee
        end
      SRC
      Probe.write(root,"app/models/cent_price.rb", <<~SRC)
        class CentPrice < Price
          attribute :fee, :decimal, scale: 2
        end
      SRC
      Probe.write(root,"app/models/receipt.rb", <<~SRC)
        class Receipt < ApplicationRecord
          self.table_name = "orders"
          belongs_to :price, foreign_key: :customer_id, optional: true
          def direct = price&.fee
          def indirect = price&.shown
          def caller_fee = fee_of(Price.new(fee: "12.55"))
          def caller_cent = fee_of(CentPrice.new(fee: "12.55"))
          def via_parameter
            p = price
            return unless p
            value_of(p)
          end
          private
          def value_of(record) = record.fee
          def fee_of(record) = record.fee
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        [Price, CentPrice].each do |k|
          record = k.new(fee: "12.55")
          receipt = Receipt.new(price: record)
          abort unless [receipt.direct, receipt.indirect, receipt.via_parameter].all? { _1.class == record.fee.class }
          abort unless receipt.caller_fee.is_a?(Integer) && receipt.caller_cent.is_a?(BigDecimal)
          p [record.fee.class, record.shown.class, record.method(:shown).owner.name.to_sym]
        end
      SRC
      out,err,ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      puts out
      assert_equal ["[Integer, Integer, :Price]", "[BigDecimal, BigDecimal, :Price]"], out.lines.last(2).map(&:strip)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      errors = []
      calls = File.readlines(File.join(root, "sig/sigfactory/receipt.rbs"))
      %w[price direct indirect via_parameter value_of caller_fee caller_cent fee_of].each do |method|
        row = calls.find { _1.include?("def #{method}:") }
        refute_nil row, method
        puts row
        next if method == "price"

        result = row.split(" -> ").last.strip
        next if result == "untyped"

        required = case method
                   when "caller_fee" then ["::Integer"]
                   when "caller_cent" then ["::BigDecimal"]
                   else %w[::Integer ::BigDecimal]
                   end
        errors << [method, result] unless required.all? { result.include?(_1) }
      end
      %w[price cent_price].each do |name|
        rows = File.readlines(File.join(root,"sig/sigfactory/#{name}.rbs")).grep(/def (fee|shown):/)
        p [name,rows]
        expected = name == "price" ? "::Integer" : "::BigDecimal"
        reader = rows.find { _1.include?("def fee:") }
        errors << [name, reader] unless reader && (reader.include?(expected) || reader.end_with?("-> untyped\n"))
        if name == "price"
          shown = rows.find { _1.include?("def shown:") }
          result = shown.to_s.split(" -> ").last.to_s.strip
          errors << [:shown, result] unless result == "untyped" || %w[::Integer ::BigDecimal].all? { result.include?(_1) }
        end
      end
      assert_empty errors
    end
  end
end
