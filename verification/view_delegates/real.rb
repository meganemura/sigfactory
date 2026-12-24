load File.join(__dir__, "forms.rb")
FORMS.each do |name, (files, _, run)|
  pid = fork do
    gave = begin
      files.each { |path, text| next if path.start_with?("config", "test"); full = Rails.root.join(path); eval(text.gsub(/^class (\w+) </) { |all| all }, TOPLEVEL_BINDING, path) }
      eval(files["config/routes.rb"]) if files["config/routes.rb"]
      ReceiptMailer.helper(MoneyHelper, OrderLineHelper)
      ActionMailer::Base.default_url_options = { host: "x" }
      view = ReceiptMailer.new.view_context
      value = eval(run)
      "#{value.class} #{value.inspect[0, 60]}"
    rescue Exception => e
      "raised #{e.class} #{e.message[0, 90]}"
    end
    $stdout.puts "real #{name}: #{gave}"; $stdout.flush; exit!
  end
  Process.wait(pid)
end
