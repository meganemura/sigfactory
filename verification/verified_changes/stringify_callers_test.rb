# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "stringify_callers"

class StringifyCallersTest < Minitest::Test
  Probe = VerifiedChanges::StringifyCallers

  def test_local_and_unconfirmed_sites_remain_separate
    Dir.mktmpdir do |root|
      %w[db app].each { Dir.mkdir(File.join(root, _1)) }
      File.write(File.join(root, "db/schema.rb"), <<~RUBY)
        ActiveRecord::Schema[7.1].define(version: 1) do
          create_table "notes" do |t|
            t.text "body"
          end
        end
      RUBY
      File.write(File.join(root, "app/note.rb"), <<~RUBY)
        class Note
          def label = body.to_s
          def masked = label.blank?
          def seen = self.label.nil?
          def direct = label
          def branch = (true if label)
          def safe = label&.nil?
          def other(x) = consume(key: x.label)
          def spread(x, opts) = consume(key: x.label, **opts)
          def unrelated = other.label
        end
      RUBY
      evidence = []
      report = Probe.scan(root) { |_, _, _, owner, required| evidence << [owner, required] }
      assert_equal [[:Note, false]], evidence
      assert_equal 1, report[:targets]
      assert_equal 5, report[:local_callers]
      assert_equal 3, report[:sites][:name_only]
      assert_equal 1, report[:sites][:unknown]
      assert_equal({ stable: 1, nil_witness: 3 }, report[:local_templates])
      assert_equal({ nil_witness: 1 }, report[:unconfirmed_keyword_sites])
    end
  end

  def test_all_observers
    modes = Probe::OPS.values + %i[value truth keyword]
    assert_equal({ stable: 11, nil_witness: 5 }, Probe.verify(modes.product([true, false])))
    assert_raises(Probe::Unknown) { Probe.verify([[:size, false]]) }
  end
end
