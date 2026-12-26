# frozen_string_literal: true

# A gem that takes Devise's name beside a copy of the shop, whose bundle
# holds no Devise. It has the methods that give the mailer of a record, with
# the bodies of Devise's own, which the shipped contract holds to the ones
# someone read, and the rest of what such a model needs to boot. It sits
# beside the app, since code below the app's root is the app's own.
module DeviseStandIn
  GEM = {
    "devise.gemspec" => <<~RUBY,
      Gem::Specification.new { |s| s.name = "devise"; s.version = "5.0.4"; s.summary = "A stand-in"; s.authors = ["none"]; s.files = Dir["lib/**/*.rb"] }
    RUBY
    "lib/devise.rb" => <<~RUBY,
      module Devise
        class Getter
          def initialize(name)
            @name = name
          end

          def get
            # TODO: Remove AS::Dependencies usage when dropping support to Rails < 7.
            if ActiveSupport::Dependencies.respond_to?(:constantize)
              ActiveSupport::Dependencies.constantize(@name)
            else
              @name.constantize
            end
          end
        end

        def self.ref(arg) = Getter.new(arg)

        def self.mailer
          @@mailer_ref.get
        end

        def self.mailer=(class_name)
          @@mailer_ref = ref(class_name)
        end
        self.mailer = "Devise::Mailer"

        def self.setup = yield(self)
        def self.parent_mailer = "ActionMailer::Base"
        autoload :Mailer, "devise/mailer"
      end
      require "devise/models/authenticatable"
    RUBY
    "lib/devise/mailer.rb" => <<~RUBY,
      class Devise::Mailer < Devise.parent_mailer.constantize
        def reset_password_instructions(record, token, opts = {}) = mail(to: record.email, body: token)
      end
    RUBY
    "lib/devise/models/authenticatable.rb" => <<~RUBY
      module Devise
        module Models
          module Authenticatable
            protected

            def devise_mailer
              Devise.mailer
            end

            def send_devise_notification(notification, *args)
              message = devise_mailer.send(notification, self, *args)
              message.deliver_now
            end
          end
        end
      end
    RUBY
  }.freeze

  # Writes the gem beside the app and puts it into the app's bundle.
  def self.lay(app)
    GEM.each do |path, text|
      full = File.expand_path("../devise/#{path}", app)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text)
    end
    File.write(File.join(app, "Gemfile"), "\ngem \"devise\", path: \"../devise\"\n", mode: "a")
    lock = File.join(app, "Gemfile.lock")
    text = File.read(lock)
    text = "PATH\n  remote: ../devise\n  specs:\n    devise (5.0.4)\n\n#{text}"
    text = text.sub("\nDEPENDENCIES\n", "\nDEPENDENCIES\n  devise!\n").sub("\nCHECKSUMS\n", "\nCHECKSUMS\n  devise (5.0.4)\n")
    File.write(lock, text)
  end
end
