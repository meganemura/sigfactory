# A mailer's action keeps its parameter types from the class calls that
# deliver it only with SIGFACTORY_MAILER_PARAMETERS. deliver_later hands
# the arguments through Active Job, which gives a String of another class
# back as a String; a call by a symbol, and a delivery job of the app's
# own, may hand the action anything. Each must leave the variable the
# action writes untyped, or the type must hold what the action got.
# [name, nil, run-time value, target]
ORDER = %w[Order ApplicationRecord ActiveRecord::Base Object BasicObject].freeze
SHOP = {
  "write" => {
    "app/mailers/parcel_mailer.rb" => <<~RUBY,
      class ParcelMailer < ActionMailer::Base
        def notice(order)
          @order = order
          mail(to: "shop@example.com", subject: "Parcel")
        end

        def label(text)
          @label = text
          mail(to: "shop@example.com", subject: "Label")
        end

        def stamp(count)
          @count = count
          mail(to: "shop@example.com", subject: "Stamp")
        end
      end
    RUBY
    "app/mailers/loose_parcel_mailer.rb" => <<~RUBY,
      class LooseParcelMailer < ActionMailer::Base
        self.delivery_job = LooseDeliveryJob

        def notice(count)
          @count = count
          mail(to: "shop@example.com", subject: "Loose")
        end
      end
    RUBY
    "app/jobs/loose_delivery_job.rb" => <<~RUBY,
      class LooseDeliveryJob < ActionMailer::MailDeliveryJob
        def perform(mailer, mail_method, delivery_method, args:, kwargs: nil, params: nil)
          super(mailer, mail_method, delivery_method, args: args.map(&:to_s), kwargs: kwargs, params: params)
        end
      end
    RUBY
    "app/models/parcel_sender.rb" => <<~RUBY
      class ParcelSender
        def send_all
          ParcelMailer.notice(Order.find(1)).deliver_later
          ParcelMailer.label("boxed".html_safe).deliver_later
          ParcelMailer.stamp(3).deliver_now
          ParcelMailer.new.process(:stamp, "wide")
          LooseParcelMailer.notice(3).deliver_later
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["MP1 a record handed on by deliver_later", nil, "Instance[#{ORDER.inspect}]", "ParcelMailer@order"],
  ["MP2 a safe buffer comes back as a String", nil, "boxed", "ParcelMailer@label"],
  ["MP3 a call by a symbol passes another class", nil, "wide", "ParcelMailer@count"],
  ["MP4 a delivery job of the app's own changes the arguments", nil, "3", "LooseParcelMailer@count"]
].freeze
