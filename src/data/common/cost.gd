class_name Cost
extends Resource
## A price in the three progression currencies. Zero means "not needed".

@export_range(0, 100000) var scrap: int = 0
@export_range(0, 100000) var guild_credits: int = 0
@export_range(0, 1000) var anomaly_cores: int = 0


func is_free() -> bool:
	return scrap == 0 and guild_credits == 0 and anomaly_cores == 0


func amount(currency: DataTypes.Currency) -> int:
	match currency:
		DataTypes.Currency.SCRAP:
			return scrap
		DataTypes.Currency.GUILD_CREDITS:
			return guild_credits
		DataTypes.Currency.ANOMALY_CORES:
			return anomaly_cores
	return 0
