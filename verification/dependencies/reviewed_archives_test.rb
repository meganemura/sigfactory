# frozen_string_literal: true

require "minitest/autorun"
require_relative "reviewed_archives"

class ReviewedArchivesTest < Minitest::Test
  def test_the_source_snapshot_has_no_release_archive
    %w[actionpack actionview activemodel activerecord].each do |name|
      refute ReviewedArchives.published?("#{name}-8.2.0.alpha")
      assert ReviewedArchives.published?("#{name}-8.1.4.1")
    end
    assert ReviewedArchives.published?("another-8.2.0.alpha")
  end

  def test_a_generator_can_come_from_another_gem
    reviewed = ContractFiles.read_reviews(MethodDigests::LOCK)
    # The reset token finder belongs to Active Record. Active Model
    # defines the method that generates it.
    ids = ReviewedArchives.ids(reviewed)
    key = reviewed.keys.find { _1.end_with?(" ActiveModel::SecurePassword::ClassMethods#has_secure_password@0") }
    archives = reviewed.fetch(key).fetch("reviewed").values
    refute_empty archives
    assert_empty archives - ids
  end
end
