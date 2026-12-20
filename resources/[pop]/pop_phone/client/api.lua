-- Exports client (exports.pop_phone:<Nom>).

PhoneC = PhoneC or {}

exports('IsOpen', function() return PhoneC.IsOpen() end)
exports('Close', function() PhoneC.Close() end)
exports('Open', function() PhoneC.Open() end)
