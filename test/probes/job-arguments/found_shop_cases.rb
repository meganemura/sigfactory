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
TAKES = "\n  def perform(coupon = nil)\n    coupon\n  end\n"
job = ->(name, wrap, above = "ActiveJob::Base") { "class #{name} < #{above}\n#{wrap}#{TAKES}end\n" }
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
# The value that perform gets: verification/contracts/gems/activejob/job_arguments runs such jobs.
COUPON = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["found by its id", nil, COUPON, "FoundJob#perform(coupon)"],
  ["written again by a later callback", nil, "\"late\"", "LateJob#perform(coupon)"],
  ["found on a condition", nil, "1", "MaybeJob#perform(coupon)"],
  ["left out by the call", nil, "nil", "ShortJob#perform(coupon)"],
  ["run with no callback", nil, "1", "DirectJob#perform(coupon)"],
  ["an id that is a String", nil, "\"1\"", "WordJob#perform(coupon)"]
].freeze
