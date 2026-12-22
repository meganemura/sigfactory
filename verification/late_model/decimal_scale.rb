require "test_helper"
class DecimalScaleTest < Minitest::Test
  def test_readers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      scales = [nil, 2, 0, -1, false, 1.0]
      names = scales.each_index.map { "fee#{_1}" }
      attrs = names.zip(scales).map { |name, scale| "  attribute :#{name}, :decimal, scale: #{scale.inspect}" }
      Probe.write(root,"app/models/price.rb", (["class Price < ApplicationRecord", '  self.table_name = "orders"'] + attrs + ["end"]).join("\n"))
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        puts #{names.inspect}.map { |name| Price.new(name => "12.55").public_send(name).class.name }
      SRC
      out,err,ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      p out.lines.last(names.size)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      rows = File.readlines(File.join(root,"sig/sigfactory/price.rbs")).grep(/def fee\d:/)
      puts rows
      assert_equal names.size, rows.size
      wrong = names.zip(scales, out.lines.last(names.size)).filter_map do |name, scale, actual|
        row = rows.find { _1.include?("def #{name}:") }
        expected = "-> ::#{actual.strip}?"
        next if row.strip.end_with?(expected) || (!scale.nil? && !scale.is_a?(Integer) && row.strip.end_with?("-> untyped"))
        [name, scale, actual.strip, row.strip]
      end
      assert_empty wrong
    end
  end
end
