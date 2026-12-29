# frozen_string_literal: true

require "minitest/autorun"
require_relative "indirect_tuples"

class IndirectTuplesTest < Minitest::Test
  def test_job
    key = ["::ShopJob",false,"perform"]
    call = ->(text) { Prism.parse(text).value.statements.body.first }
    assert_equal :job,Chain::IndirectTuples.candidate(key,call.call("ShopJob.perform_later(1)"))
    assert_nil Chain::IndirectTuples.candidate(key,call.call("OtherJob.perform_later(1)"))
  end
end
