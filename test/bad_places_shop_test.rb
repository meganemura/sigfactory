# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# One bad place in an app costs the types of that place, never the run.
class BadPlacesShopTest < Minitest::Test
  # Rails boots with each of these, and raises where one is read.
  REFUND = <<~RUBY
    class Refund < ApplicationRecord
      self.table_name = "orders"
      belongs_to :customer
      belongs_to :owner, polymorphic: true
      belongs_to :lost, class_name: "Gone"
      has_many :line_items, foreign_key: :order_id
      has_many :vouchers, through: :line_items, source: :voucher
      has_many :stamps, through: :owner, source: :stamp
      has_many :labels, through: :lost, source: :label
      has_one :seal, class_name: "Gone", inverse_of: :refund
      delegate_missing_to :lost
      has_many :notes, through: :nowhere
      has_many :copies, class_name: "Refund", foreign_key: :customer_id
      has_many :rounds, through: :copies, source: :rounds
      has_many :nested, through: :copies, source: :vouchers

      def first_voucher = vouchers.first
    end
  RUBY

  FILES = {
    "app/models/refund.rb" => REFUND,
    "app/models/caf.rb" => "# caf\xE9\nclass Caf\n  def size = 1\nend\n",
    "app/models/old_text.rb" => "# encoding: iso-8859-1\nclass OldText\n  NAME = \"caf\xE9\"\n  def name = NAME\nend\n",
    "app/models/sniff.rb" => "class Sniff\n  GIF = \"GIF\\xFF\"\n  ALL = %W[\\xFF\\xD8 png]\n  def gif?(head, json) = head.start_with?(GIF) && json.set!(\"\\xFE\") && head.send(\"\\xFF\")\nend\n",
    "app/models/tail.rb" => "class Tail\n  def size = 1\nend\n__END__\n\xFF\xFE json\n",
    "app/views/orders/_stamp.html.erb" => "<p>caf\xE9 <%= \"\\xFF\" %></p>\n",
    "config/initializers/stamp.rb" => "# caf\xE9 json\nSTAMP = \"\\xFF\"\n",
    "lib/tasks/stamp.rake" => "# caf\xE9 json\ntask(:stamp) { \"\\xFF\" }\n",
    "test/models/stamp_test.rb" => "# caf\xE9 json\nclass StampTest < ActiveSupport::TestCase\n  test(\"\\xFF\") { assert_equal \"\\xFF\", 1.to_s }\nend\n",
    "script/stamp" => "#!/usr/bin/env ruby\n# caf\xE9 json\nputs \"\\xFF\"\n"
  }.freeze

  def test_every_command_reads_past_them
    skip Shop.missing if Shop.missing

    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "# caf\xE9\nSigfactory.infer_types = true\n", mode: "ab")
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.binwrite(File.join(dir, path), text)
      end
      { "rbs" => 0, "check" => 1, "untyped" => 0, "assumed" => 0 }.each do |command, wanted|
        status, _out, err = Shop.sigfactory(dir, command)
        assert_equal wanted, status, "#{command}: #{err}"
      end

      left = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).models.find { _1.name == "Refund" }.untyped.to_h { [_1.subject, _1.reason] }
      assert_match(/through line_items, whose model has no association/, left.fetch("association vouchers"))
      assert_match(/through owner, and Rails cannot say/, left.fetch("association stamps"))
      assert_match(/through lost, and Rails cannot say/, left.fetch("association labels"))
      assert_match(/through nowhere, which Refund does not define/, left.fetch("association notes"))
      assert_match(/lead back to itself/, left.fetch("association rounds"))
      assert_match(/class cannot be loaded/, left.fetch("association seal"))
      assert_match(/an association whose class cannot be loaded/, left.fetch("delegate_missing_to lost"))
      assert_match(/takes its records from vouchers of Refund/, left.fetch("association nested"))
      # The other parts of the same files have their types.
      assert_match(/def size: .* -> ::Integer/, File.read(File.join(dir, "sig/sigfactory/tail.rbs")))
      assert_match(/def customer: \(\) -> ::Customer/, File.read(File.join(dir, "sig/sigfactory/refund.rbs")))
    end
  end
end
