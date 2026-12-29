# Offline checks for the public issue forms and the private reporting link.
require "yaml"

root = File.expand_path("..", __dir__)
templates = File.join(root, ".github", "ISSUE_TEMPLATE")
advisory = "https://github.com/4Noyis/kiyi/security/advisories/new"
mailbox = "security@kiyi.dev"
policy = File.read(File.join(root, "SECURITY.md"))
abort "Check the private reporting URL in SECURITY.md" unless policy.include?("](#{advisory})")

abort "Check the fallback address in SECURITY.md" unless policy.include?("[#{mailbox}](mailto:#{mailbox})")

forms = {
  "bug_report" => %w[environment profile steps behavior],
  "feature_request" => %w[need outcome]
}
forms.each do |name, required|
  form = YAML.safe_load(File.read(File.join(templates, "#{name}.yml")))
  %w[name description].each do |key|
    abort "#{name}: missing #{key}" if form[key].to_s.strip.empty?
  end

  intro, *fields = form.fetch("body")
  guidance = intro.dig("attributes", "value")
  unless intro["type"] == "markdown" && guidance.include?("](#{advisory})") &&
         guidance.match?(/public/i) && guidance.match?(/credentials/i) && guidance.match?(/raw logs/i)
    abort "#{name}: put the public warning and private reporting link before the fields"
  end

  unless guidance.match?(/email #{Regexp.escape(mailbox)}\.(?:\s|$)/)
    abort "#{name}: check the fallback security address"
  end

  ids = fields.map { |field| field.fetch("id") }
  abort "#{name}: duplicate field IDs" unless ids.uniq == ids
  required.each do |id|
    field = fields.find { |item| item["id"] == id }
    abort "#{name}: missing required #{id}" unless field && field.dig("validations", "required") == true
  end
  if name == "bug_report"
    privacy = fields.find { |item| item["id"] == "privacy" }
    unless privacy && privacy["type"] == "checkboxes" && privacy.dig("attributes", "options", 0, "required") == true
      abort "#{name}: missing required privacy confirmation"
    end
  end
end

config = YAML.safe_load(File.read(File.join(templates, "config.yml")))
unless config.fetch("contact_links").any? { |link| link["url"] == advisory }
  abort "Missing private reporting link in the issue chooser"
end
puts "Issue forms and private reporting links passed."
