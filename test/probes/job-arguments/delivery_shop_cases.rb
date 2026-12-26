# A callback on Action Mailer's own delivery job, in a file that the check does
# not read, changes what an action gets, and no call of the action shows it.
# It may change any mail, so no action of the file keeps a type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/mailers/parcel_mailer.rb" => "class ParcelMailer < ActionMailer::Base\n  def packed(size) = mail(to: \"shop@example.com\", subject: size.inspect)\nend\n",
    "config/initializers/wide.rb" => <<~RUBY,
      Rails.application.config.after_initialize do
        ActionMailer::MailDeliveryJob.before_perform { |job| job.arguments.last[:args] = ["wide"] }
      end
    RUBY
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    ParcelMailer.packed(1).deliver_later\n  end\nend\n"
  }
}.freeze
CASES = [["JD a callback on the delivery job", nil, '"wide"', "ParcelMailer#packed(size)"]].freeze
