# Run from target with INFER=1 bundle exec ruby -Itest PATH. Without INFER, only the reader declarations are compared.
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
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        [Price, CentPrice].each do |k|
          record = k.new(fee: "12.55")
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
