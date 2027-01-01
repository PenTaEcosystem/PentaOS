# PentaOS: tạo sẵn tài khoản Chatwoot cho Penta Business. Chạy lại nhiều lần được.
#   docker exec -e ADMIN_EMAIL=.. -e ADMIN_PASSWORD=.. -e BOT_URL=.. chatwoot-rails-1 bundle exec rails runner /tmp/penta-setup.rb
email = ENV.fetch('ADMIN_EMAIL')
password = ENV.fetch('ADMIN_PASSWORD')
name = ENV.fetch('ACCOUNT_NAME', 'Penta Business')

account = Account.find_by(name: name) || Account.create!(name: name, locale: 'vi')

user = User.find_by(email: email)
unless user
  user = User.new(name: 'Quản trị', email: email, password: password, password_confirmation: password)
  user.skip_confirmation! if user.respond_to?(:skip_confirmation!)
  user.save!
end
user.update_column(:type, 'SuperAdmin') if user.has_attribute?(:type)
AccountUser.find_or_create_by!(account_id: account.id, user_id: user.id) { |au| au.role = :administrator }

# Bot AI: Chatwoot gửi tin của khách sang Bridge (có ký HMAC bằng bot.secret)
bot = AgentBot.find_by(name: 'Penta AI', account_id: account.id) ||
      AgentBot.create!(name: 'Penta AI', account_id: account.id, outgoing_url: ENV.fetch('BOT_URL'))
bot.update!(outgoing_url: ENV.fetch('BOT_URL'))

# Hộp thư Website (khung chat nhúng vào trang web công ty), giao cho bot trả lời trước
inbox = account.inboxes.find_by(name: 'Website')
unless inbox
  channel = Channel::WebWidget.create!(account: account, website_url: ENV.fetch('SITE_URL', 'http://localhost:8080'),
                                       widget_color: '#1f1f1f')
  inbox = account.inboxes.create!(name: 'Website', channel: channel)
end
InboxMember.find_or_create_by!(inbox: inbox, user: user)
AgentBotInbox.find_or_create_by!(inbox: inbox) { |abi| abi.agent_bot = bot }

# Platform App: ERPNext dùng để đăng nhập một lần sang Chatwoot
app = PlatformApp.find_by(name: 'Penta ERP') || PlatformApp.create!(name: 'Penta ERP')
PlatformAppPermissible.find_or_create_by!(platform_app: app, permissible: account)
PlatformAppPermissible.find_or_create_by!(platform_app: app, permissible: user)

puts "PB_ACCOUNT_ID=#{account.id}"
puts "PB_BOT_TOKEN=#{bot.access_token.token}"
puts "PB_BOT_SECRET=#{bot.secret}"
puts "PB_PLATFORM_TOKEN=#{app.access_token.token}"
puts "PB_WEBSITE_TOKEN=#{inbox.channel.website_token}"
