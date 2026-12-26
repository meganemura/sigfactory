# A before_action that a concern brings writes a variable, and a def reads
# it. Rails runs the callbacks in their order around a dispatched action, so
# the read sees the write, unless the def also runs in another way: the
# booted shop shows each. One concern and one variable a controller, so that
# a case changes the answer of its own controller alone.
def self.scoped(name, body = "@zone = \"west\"", macro = "before_action :set_zone")
  <<~RUBY
    module #{name}Zoned
      extend ActiveSupport::Concern
      included do
        #{macro}
      end
      private def set_zone
        #{body}
      end
      private def zone_name = @zone
    end
  RUBY
end

def self.on(name, body)
  <<~RUBY
    class #{name}Controller < ActionController::Base
      include #{name}Zoned
    #{body.gsub(/^/, "  ")}
    end
  RUBY
end

FORMS = {
  "Held" => ["def show = render(plain: zone_name)"],
  "Handler" => ["rescue_from(KeyError) { render plain: zone_name }\nprepend_before_action { raise KeyError }\ndef show = render(plain: zone_name)"],
  "Named" => ["rescue_from KeyError, with: :zone_name\nprepend_before_action { raise KeyError }\ndef show = render(plain: zone_name)"],
  "Early" => ["prepend_before_action :look\ndef show = render(plain: zone_name)\nprivate def look = zone_name.to_s"],
  "Some" => ["def show = render(plain: zone_name)\ndef other = render(plain: zone_name)", nil, "before_action :set_zone, only: :show"],
  "Maybe" => ["def show = render(plain: zone_name)", "@zone = \"west\" if params[:zone]"],
  "When" => ["def show = render(plain: zone_name)", nil, "before_action :set_zone, if: -> { params[:zone] }"],
  "Around" => ["prepend_around_action :watch\ndef show = render(plain: zone_name)\nprivate def watch\n  zone_name.to_s\n  yield\nend"],
  "Skipped" => ["skip_before_action :set_zone, only: :show\ndef show = render(plain: zone_name)"],
  "Hooked" => ["def show = render(plain: zone_name)\nprivate def process_action(*)\n  zone_name.to_s\n  super\nend"],
  "Options" => ["def show = render(plain: zone_name)\ndef default_url_options = { zone: zone_name }\nprepend_before_action { url_for(controller: \"home\") rescue nil }"]
}.freeze

SHOP = {
  "write" => FORMS.to_h { |name, (body, write, macro)|
    ["app/controllers/#{name.downcase}_controller.rb", on(name, body)]
  }.merge(FORMS.to_h { |name, (_, write, macro)|
    ["app/controllers/concerns/#{name.downcase}_zoned.rb", scoped(name, *[write || "@zone = \"west\"", macro].compact)]
  }).merge("app/models/sender.rb" => <<~RUBY)
    class Sender
      def tell(line, name) = line.public_send(name)
    end
  RUBY
}.freeze

CASES = [
  ["A callback of a concern writes first", nil, '"west"', "HeldController@zone"],
  *(FORMS.keys - ["Held"]).map { |name| ["#{name}: a read ahead of the write", nil, "nil", "#{name}Controller@zone"] }
].freeze
