# Controls that keep their types in the shop as it is: a job, and a mail, whose argument is a plain record, beside one with a number. All untyped means that a
# line of the shop closes every job, and then the other files here show nothing.
SHOP = {
  "write" => {
    "app/jobs/coupon_job.rb" => "class CouponJob < ActiveJob::Base\n  def perform(coupon)\n    coupon.id\n  end\nend\n",
    "app/jobs/size_job.rb" => "class SizeJob < ActiveJob::Base\n  def perform(size)\n    size + 1\n  end\nend\n",
    "app/mailers/coupon_mailer.rb" => "class CouponMailer < ActionMailer::Base\n  def offered(coupon)\n    coupon.id\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"x\", body: \"y\")\n  end\nend\n",
    "app/models/coupon_sender.rb" => "class CouponSender\n  def self.send_all\n    coupon = Coupon.create!(code: \"z\", percent: 1)\n    CouponJob.perform_later(coupon)\n    SizeJob.perform_later(1)\n    CouponMailer.offered(coupon).deliver_later\n  end\nend\n"
  }
}.freeze
COUPON = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["record control job", nil, COUPON, "CouponJob#perform(coupon)"],
  ["record control size", nil, "1", "SizeJob#perform(size)"],
  ["record control mail", nil, COUPON, "CouponMailer#offered(coupon)"]
].freeze
