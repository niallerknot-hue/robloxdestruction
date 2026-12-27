--!strict
-- Numbers shared by the railway's server and client
return table.freeze({
	Gauge = 5, -- studs between the rails
	CartLength = 9,
	CartWidth = 5.5,
	Seats = 4, -- the driver and three passengers
	MaxSpeed = 42,
	ReverseSpeed = 42,
	Acceleration = 14,
	Braking = 24,
	PlaceReach = 30, -- how far from the track a player can stand to place a cart
	AbandonSeconds = 60, -- an empty cart goes back to its owner after this
	Folder = "RailCarts", -- in workspace
	CounterTag = "RailCartCounter",
	ToolName = "Rail Cart",
	SeatAttribute = "RailCartSeat",
	OwnerAttribute = "OwnerUserId",
	SpeedAttribute = "Speed", -- signed, studs per second
	DistanceAttribute = "Distance",
})
