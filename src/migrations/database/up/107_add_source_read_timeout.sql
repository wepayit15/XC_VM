-- XC_DM v037: seconds ffmpeg waits for data from an HTTP(S) source before it
-- gives up (-rw_timeout), so a source connection that hangs is retried by the
-- stream monitor instead of stalling an on-demand start (11 s seen). 0 = off.
ALTER TABLE `settings`
      ADD COLUMN IF NOT EXISTS `source_read_timeout` int(11) DEFAULT 15 AFTER `on_demand_instant_off_grace`;
