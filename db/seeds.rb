users = [
  {
    username: "nakashima",
    totp_secret: "HXDMVJECJJWSRB3HWIZR4IFUGFTMXBOZ",
    last_otp_timestamp: 0
  },
  {
    username: "sato",
    totp_secret: "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP",
    last_otp_timestamp: 0
  },
  {
    username: "suzuki",
    totp_secret: "KZXW6YTBON2XEZJOHU6T2PJ5GEZDGNBV",
    last_otp_timestamp: 0
  }
]

users.each do |attributes|
  User.find_or_create_by!(username: attributes[:username]) do |user|
    user.assign_attributes(attributes)
  end
end
