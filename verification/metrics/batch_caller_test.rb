# frozen_string_literal: true

require_relative "batch_diff_test"
require_relative "batch_caller"

class BatchDiffTest
  def read(*rows)
    source(*rows).delete_suffix(")") + ", returning: [:id]).rows.first"
  end

  def test_caller
    a, b, c = [1,1,0], [2,2,0], [1,2,0]
    x, y = read(a,b), read(b,a)
    assert_equal :first_unverified, BatchCaller.compare(x, y, [])
    assert_equal :preserved_read, BatchCaller.compare(x.sub("first","size"), y.sub("first","length"), [])
    assert_equal :preserved_read, BatchCaller.compare(read(a,a,c), read(a,c,a), [source(b)])
    [x.sub("first","size"), x.sub("first","first(2)"), x.sub(":id",":alternate"),
     x.sub(".rows","&.rows"), x + " { 1 }", x + "; other"].each do |bad|
      assert_equal :unsupported, BatchCaller.compare(bad, y, [])
    end
  end
end
