# An around_perform that puts the record in the place of the id a job was handed, so perform gets the record. Beside the control, forms where perform gets
# something else: a callback that a subclass writes ahead of perform, one with a condition, a call that leaves the argument out, a direct call of perform, and an
# id of another class.
WRAP = <<~RUBY
  around_perform%s do |job, block|
    coupon_or_id = job.arguments[0]
    coupon = if coupon_or_id.is_a?(Integer)
      Coupon.find(coupon_or_id)
    else
      coupon_or_id
    end
    job.arguments[0] = coupon
    block.call
  end
RUBY
SEEN = "\n  def self.seen = (@seen ||= [])\n\n  def perform(coupon = :none, more = nil)\n    self.class.seen << coupon\n    coupon\n  end\n"
job = ->(name, wrap, above = "ActiveJob::Base") { "class #{name} < #{above}\n#{wrap}#{SEEN}end\n" }
SHOP = {
  "write" => {
    "app/jobs/coupon_based_job.rb" => "class CouponBasedJob < ActiveJob::Base\n#{format(WRAP, "")}end\n",
    "app/jobs/found_job.rb" => job.call("FoundJob", "", "CouponBasedJob"),
    "app/jobs/late_job.rb" => job.call("LateJob", "  before_perform { |job| job.arguments[0] = \"late\" }\n", "CouponBasedJob"),
    "app/jobs/maybe_job.rb" => job.call("MaybeJob", format(WRAP, "(if: :never?)") + "  def never? = false\n"),
    "app/jobs/short_job.rb" => job.call("ShortJob", "", "CouponBasedJob"),
    "app/jobs/direct_job.rb" => job.call("DirectJob", "", "CouponBasedJob"),
    "app/jobs/word_job.rb" => job.call("WordJob", "", "CouponBasedJob"),
    "app/models/coupon_finder.rb" => <<~RUBY
      class CouponFinder
        def self.run
          coupon = Coupon.create!(code: "z", percent: 1)
          FoundJob.perform_later(coupon.id)
          FoundJob.perform_now(coupon)
          LateJob.perform_now(coupon.id)
          MaybeJob.perform_now(coupon.id)
          ShortJob.perform_now(coupon.id)
          ShortJob.perform_now
          DirectJob.perform_now(coupon.id)
          DirectJob.new.perform(coupon.id)
          WordJob.perform_now(coupon.id.to_s)
          coupon
        end
      end
    RUBY
  }
}.freeze
now = ->(name, call) { "(coupon = Coupon.create!(code: \"z\", percent: 1); #{name}.#{call}; #{name}.seen.last)" }
CASES = [
  ["found by its id", nil, now.call("FoundJob", "perform_now(coupon.id)"), "FoundJob#perform(coupon)"],
  ["found after a queue", nil, "(coupon = Coupon.create!(code: \"z\", percent: 1); ActiveJob::Base.execute(FoundJob.new(coupon.id).serialize); FoundJob.seen.last)", "FoundJob#perform(coupon)"],
  ["found as the record", nil, now.call("FoundJob", "perform_now(coupon)"), "FoundJob#perform(coupon)"],
  ["written again by a later callback", nil, now.call("LateJob", "perform_now(coupon.id)"), "LateJob#perform(coupon)"],
  ["found on a condition", nil, now.call("MaybeJob", "perform_now(coupon.id)"), "MaybeJob#perform(coupon)"],
  ["left out by the call", nil, now.call("ShortJob", "perform_now"), "ShortJob#perform(coupon)"],
  ["run with no callback", nil, now.call("DirectJob", "new.perform(coupon.id)"), "DirectJob#perform(coupon)"],
  ["an id that is a String", nil, now.call("WordJob", "perform_now(coupon.id.to_s)"), "WordJob#perform(coupon)"]
].freeze
