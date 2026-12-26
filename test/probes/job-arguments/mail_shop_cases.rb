# A mailer's action takes its type from the calls on the mailer's class. Each
# mailer here gets a String by another way, so the type must hold it, or the
# parameter stays untyped. The last case is the control that keeps its type.
# [name, nil, run-time value, target]
WAYS = {
  "Later" => "LaterMailer.packed(\"wide\".html_safe).deliver_later",
  "With" => "WithMailer.with(a: 1).packed(\"wide\").deliver_now",
  "Made" => "MadeMailer.new.process(:packed, \"wide\")",
  "Sent" => "SentMailer.public_send(:packed, \"wide\").deliver_now",
  "Bound" => "BoundMailer.instance_method(:packed).bind_call(BoundMailer.new, \"wide\")",
  "Mapped" => "[\"wide\"].map(&MappedMailer.method(:packed))",
  "Local" => "mailer = LocalMailer; mailer.packed(\"wide\").deliver_now",
  "Then" => "ThenMailer.then { _1.packed(\"wide\").deliver_now }",
  "Safe" => "SafeMailer&.packed(\"wide\")&.deliver_now",
  "Splat" => "SplatMailer.packed(*[\"wide\"]).deliver_now",
  "Own" => "OwnMailer.wide",
  "Inner" => "InnerMailer.other.deliver_now",
  "Aliased" => "AliasedMailer.later(\"wide\").deliver_now",
  "Below" => "SmallerMailer.packed(\"wide\").deliver_now",
  "Task" => "nil",
  "Script" => "nil",
  "Paged" => "nil"
}.freeze
BODIES = {
  "Own" => "def self.wide = packed(\"wide\").deliver_now",
  "Inner" => "def other = packed(\"wide\")",
  "Aliased" => "class << self\n    def later(...) = packed(...)\n  end"
}.freeze
SHOP = {
  "write" => {
    **[*WAYS.keys, "Plain"].to_h do |name|
      ["app/mailers/#{name.downcase}_mailer.rb", <<~RUBY]
        class #{name}Mailer < ActionMailer::Base
          #{BODIES[name]}
          def packed(size) = mail(to: "shop@example.com", subject: size.inspect)
        end
      RUBY
    end,
    "app/mailers/smaller_mailer.rb" => "class SmallerMailer < BelowMailer\nend\n",
    "lib/tasks/parcel.rake" => "task(pack: :environment) { TaskMailer.packed(\"wide\").deliver_now }\n",
    "script/pack" => "#!/usr/bin/env ruby\nScriptMailer.packed(\"wide\").deliver_now\n",
    "app/views/orders/_wide.html.erb" => "<% PagedMailer.packed(\"wide\").deliver_later %>\n",
    "app/models/parcel_sender.rb" => <<~RUBY
      class ParcelSender
        def send_all
          PlainMailer.packed(1).deliver_later
          #{WAYS.keys.map { "#{_1}Mailer.packed(1).deliver_now" }.join("\n    ")}
        end

        def send_wide
          #{WAYS.values.join("\n    ")}
        end
      end
    RUBY
  }
}.freeze
CASES = [
  *WAYS.keys.map { |name| ["JM #{name}", nil, '"wide"', "#{name}Mailer#packed(size)"] },
  ["JM a call that names the mailer alone keeps its type", nil, "1", "PlainMailer#packed(size)"]
].freeze
