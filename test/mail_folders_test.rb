# frozen_string_literal: true

require "test_helper"

# Where a mailer may look for the page of a mail that names no folder.
class MailFoldersTest < Minitest::Test
  def test_a_text_that_moves_the_pages_of_a_mailer
    ["default template_path: \"notices\"", "default(from: \"a\", \"template_path\" => PATH)", "self.mailer_name = \"notices\"", "def self.mailer_name = \"notices\"",
     "class << self\n    def mailer_name = \"notices\"\n  end", "default_options[:template_path] = \"notices\"", "PLACE = { template_path: \"notices\" }",
     "def note = mail(subject: subject_of(template_path: 1))"].each do |line|
      assert Sigfactory::MailFolders.moved?(text(line)), line
    end
    ["default from: \"a\"", "def note = mail(template_path: \"notices\", template_name: \"one\")", "def note = log(message.mailer_name)", "def note = mail"].each do |line|
      refute Sigfactory::MailFolders.moved?(text(line)), line
    end
  end

  def test_a_hash_that_gets_a_key_no_text_spells
    ["def note(given)\n    given[\"template_\#{:path}\"] = \"notices\"\n    mail(given)\n  end", "def note(name) = mail(\"\#{name}\": 1)", "def note(key)\n    options = {}\n    options[key] = 1\n    mail(options)\n  end"].each do |line|
      assert Sigfactory::MailFolders.computed?(text(line)), line
    end
    ["def note\n    headers[\"X-\#{id}\"] = \"1\"\n    mail\n  end", "def note\n    options = {}\n    options[:to] = 1\n    mail(options)\n  end"].each do |line|
      refute Sigfactory::MailFolders.computed?(text(line)), line
    end
  end

  private

  def text(line) = "class NotesMailer < ApplicationMailer\n  #{line}\nend\n"
end
