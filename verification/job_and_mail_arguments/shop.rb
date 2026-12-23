# The shop of a form: a job and a mailer to attack, and one of each beside them whose parameter has a type.
require "fileutils"
FileUtils.mkdir_p("s")
JOB = "class PackJob < %s\n%s\n  def perform(size)\n    $seen_size = size\n  end\nend\n"
MAILER = "class PackMailer < ActionMailer::Base\n%s\n  def packed(size)\n    $seen_size = size\n    mail(to: \"a@example.com\", from: \"b@example.com\", subject: \"x\", body: \"y\")\n  end\nend\n"
READY = "ActiveJob::Base.queue_adapter = :inline; ActionMailer::Base.delivery_method = :test; "
KEEP = { "app/jobs/keep_job.rb" => "class KeepJob < ActiveJob::Base\n  def perform(size)\n    $kept_size = size\n  end\nend\n",
         "app/mailers/keep_mailer.rb" => "class KeepMailer < ActionMailer::Base\n  def kept(size) = mail(to: \"a@example.com\", subject: size.to_s)\nend\n" }.freeze
def write(name, target, files, wide)
  sender = "class PackSender\n  def self.keep\n    KeepJob.perform_later(1)\n    KeepMailer.kept(1).deliver_later\n  end\n\n  def self.pack\n    #{wide}\n  end\nend\n"
  shop = { "write" => KEEP.merge("app/models/pack_sender.rb" => sender).merge(files) }
  cases = [[name, nil, ":odd", target], ["#{name} control job", nil, "1", "KeepJob#perform(size)"], ["#{name} control mail", nil, "1", "KeepMailer#kept(size)"]]
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = #{"(#{READY}Rails.application.eager_load!; PackSender.pack; $seen_size)".inspect}\nCASES = #{cases.inspect}.freeze\n")
end
def job(name, body = "", files: {}, base: "ActiveJob::Base", wide: "PackJob.perform_later(1)")
  write("j_#{name}", "PackJob#perform(size)", { "app/jobs/pack_job.rb" => format(JOB, base, body) }.merge(files), wide)
end
def mail(name, body = "", files: {}, wide: "PackMailer.packed(1).deliver_later")
  write("m_#{name}", "PackMailer#packed(size)", { "app/mailers/pack_mailer.rb" => format(MAILER, body) }.merge(files), wide)
end
LOW = "PackJob.perform_later(1)\n    "
