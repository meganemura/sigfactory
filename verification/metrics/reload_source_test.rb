# frozen_string_literal: true

require "minitest/autorun"
require_relative "reload_source"

class ReloadSourceTest < Minitest::Test
  def pair(reads)
    %w[scope.reset.first! held.reload].map { ReloadSource.template(_1, reads) }
  end

  def test_cases
    result = ReloadSource.compare(*pair(ReloadSource::EXPRESSIONS.keys))
    assert_equal :changed_return, result[:status]
    assert_equal %w[nextRead], result[:cases][:missing][:changed]
    assert_equal %w[sameInstance], result[:cases][:same_marker][:changed]
    assert_equal %w[retained sameInstance], result[:cases][:different_marker][:changed]
    assert_equal :preserved_return, ReloadSource.compare(*pair(["result&.marker", "held == result"]))[:status]
  end

  def test_refuse
    before, after = pair(["held.marker"])
    [after.sub("nil", "held"), after.sub("held.reload", "held&.reload"),
     after.sub("held.marker", "result&.marker"), after.sub("[held", "publish(held); [held"),
     after.sub("held.marker", "held"), after.sub("RecordNotFound", "ActiveRecordError"),
     after + "other", "def"].each do |bad|
      assert_equal :unverified, ReloadSource.compare(before, bad)[:status]
    end
  end
end
