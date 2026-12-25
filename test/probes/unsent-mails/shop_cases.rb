# frozen_string_literal: true

# A mailer's action that ends before `mail` gives a delivery that answers every
# name of a mail with nil.
SHOP = {
  "write" => {
    "app/mailers/notes_mailer.rb" => <<~RUBY,
      class NotesMailer < ActionMailer::Base
        def note(address)
          return if address.nil?

          mail(to: address, from: "a@example.com", subject: "b", body: "c")
        end
      end
    RUBY
    "app/services/posting.rb" => <<~RUBY
      class Posting
        def parts = NotesMailer.note(nil).multipart?
        def sent = NotesMailer.note(nil).deliver
        def errors = NotesMailer.note(nil).errors
        def files = NotesMailer.note(nil).has_attachments?
        def bounced = NotesMailer.note(nil).bounced?
        def title = NotesMailer.note(nil).subject
        def text = NotesMailer.note(nil).to_s
        def later = NotesMailer.note("d@example.com").deliver_later
      end
    RUBY
  }
}.freeze
CASES = [
  ["whether a mail that is none has parts", nil, "nil", "Posting#parts"],
  ["the mail that deliver gives", nil, "nil", "Posting#sent"],
  ["its errors", nil, "nil", "Posting#errors"],
  ["whether it has files", nil, "nil", "Posting#files"],
  ["whether it bounced", nil, "nil", "Posting#bounced"],
  ["its subject", nil, "nil", "Posting#title"],
  ["its text", nil, "\"\"", "Posting#text"]
].freeze
