"""Text entities (dashboard links, colors)."""

from __future__ import annotations

from homeassistant.config_entries import ConfigEntry
from homeassistant.core import HomeAssistant
from homeassistant.helpers.entity_platform import AddEntitiesCallback

from .config_entities import COLORS, TEXTS, ConfigColor, ConfigText
from .const import CONF_DEVICE_ID, DOMAIN
from .entity import add_entities


async def async_setup_entry(hass: HomeAssistant, entry: ConfigEntry, async_add_entities: AddEntitiesCallback) -> None:
    device = hass.data[DOMAIN]["devices"][entry.data[CONF_DEVICE_ID]]
    entities = [ConfigText(device, *t) for t in TEXTS] + [ConfigColor(device, *c) for c in COLORS]
    add_entities(device, "text", async_add_entities, entities)
