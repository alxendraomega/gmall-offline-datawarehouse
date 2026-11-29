-- =========================================================================
-- 应用层 (ADS层)：报表与数据大屏直接使用的最终结果
-- =========================================================================

-- 【表1: ads_traffic_stats_by_channel 各渠道流量统计】
-- 记载数据：各渠道在近1/7/30天的访客数、停留时长、平均浏览页面、会话数、跳出率。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_traffic_stats_by_channel (
    `dt` STRING COMMENT '统计日期', `recent_days` BIGINT COMMENT '最近天数,1:最近1天,7:最近7天,30:最近30天',
    `channel` STRING COMMENT '渠道', `uv_count` BIGINT COMMENT '访客人数', `avg_duration_sec` BIGINT COMMENT '会话平均停留时长(秒)',
    `avg_page_count` BIGINT COMMENT '会话平均浏览页面数', `sv_count` BIGINT COMMENT '会话数', `bounce_rate` DECIMAL(16, 2) COMMENT '跳出率'
) COMMENT '各渠道流量统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_traffic_stats_by_channel/';

insert overwrite table ads.ads_traffic_stats_by_channel
select * from ads.ads_traffic_stats_by_channel
union
select '2022-06-08' dt, recent_days, channel, count(distinct mid), avg(during_time/1000),
       avg(page_count), count(sid), sum(if(page_count=1,1,0))/count(sid)
from dws.dws_traffic_session_page_view_1d lateral view explode(array(1,7,30)) tmp as recent_days
where dt<='2022-06-08' and dt>=date_sub('2022-06-08',recent_days-1)
group by recent_days, channel;


-- 【表2: ads_page_path 页面浏览路径分析】
-- 记载数据：用户单次会话内，从源页面(source)跳转到目标页面(target)的次数。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_page_path (
    `dt` STRING COMMENT '统计日期', `source` STRING COMMENT '跳转起始页面ID', `target` STRING COMMENT '跳转终到页面ID', `path_count` BIGINT COMMENT '跳转次数'
) COMMENT '页面浏览路径分析' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_page_path/';

insert overwrite table ads.ads_page_path
select * from ads.ads_page_path
union
select '2022-06-08' dt ,source,target,count(*)
from(
    select concat('step-',rn,':',page_id) source, concat('step-',rn+1,':',next_page_id) target
    from(
        select page_id, lead(page_id,1,null) over (partition by sid order by visit_time) as next_page_id,
               row_number() over (partition by sid order by visit_time) rn
        from dwd.dwd_traffic_page_view_inc where dt='2022-06-08'
    )t1
)t2 group by source, target;


-- 【表4: ads_repeat_purchase_by_tm 最近30日各品牌复购率统计】
-- 记载数据：各品牌在近30天内的复购率（下单>=2次的人数 / 下单>=1次的人数）。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_repeat_purchase_by_tm (
    `dt` STRING, `recent_days` BIGINT, `tm_id` STRING, `tm_name` STRING, `order_repeat_rate` DECIMAL(16, 2)
) COMMENT '最近30日各品牌复购率统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_repeat_purchase_by_tm/';

insert overwrite table ads.ads_repeat_purchase_by_tm
select * from ads.ads_repeat_purchase_by_tm
union
select '2022-06-09',30,tm_id,tm_name,
       sum(if(ordercount>=2,1,0))/sum(if(ordercount>=1,1,0))
from (
    select user_id,tm_id,tm_name,sum(order_count_30d) ordercount
    from dws.dws_trade_user_sku_order_nd where dt='2022-06-09' group by user_id, tm_id, tm_name
) tmp group by tm_id, tm_name;


-- 【表5: ads_order_stats_by_tm 各品牌商品下单统计】
-- 记载数据：各品牌在近1/7/30天的下单总数及下单总人数。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_order_stats_by_tm (
    `dt` STRING, `recent_days` BIGINT, `tm_id` STRING, `tm_name` STRING, `order_count` BIGINT, `order_user_count` BIGINT
) COMMENT '各品牌商品下单统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_order_stats_by_tm/';

insert overwrite table ads.ads_order_stats_by_tm
select * from ads.ads_order_stats_by_tm
union
select '2022-06-08',recent_days,tm_id,tm_name,sum(cast(order_count_1d as bigint)), count(distinct user_id)
from (select tm_id,tm_name,order_count_1d,user_id,recent_days from dws.dws_trade_user_sku_order_1d lateral view explode(array(1,7,30)) tmp as recent_days
      where dt<='2022-06-08'and dt>=date_sub('2022-06-08',recent_days-1)) tm
group by recent_days, tm_id, tm_name;


-- 【表6: ads_order_stats_by_cate 各品类商品下单统计】
-- 记载数据：各品类在近1/7/30天的下单总数及下单总人数。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_order_stats_by_cate (
    `dt` STRING, `recent_days` BIGINT, `category1_id` STRING, `category1_name` STRING,
    `category2_id` STRING, `category2_name` STRING, `category3_id` STRING, `category3_name` STRING,
    `order_count` BIGINT, `order_user_count` BIGINT
) COMMENT '各品类商品下单统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_order_stats_by_cate/';

insert overwrite table ads.ads_order_stats_by_cate
select * from ads.ads_order_stats_by_cate
union
select '2022-06-08',recent_days,category1_id,category1_name,category2_id, category2_name,category3_id,category3_name, sum1,count1
from (
    select '2022-06-08',category1_id,category1_name,category2_id,category2_name,category3_id,category3_name, recent_days,
           sum(cast(order_count_1d as bigint)) as sum1, count(distinct user_id) as count1
    from dws.dws_trade_user_sku_order_1d lateral view explode(array(1,7,30)) tmp as recent_days
    where dt<='2022-06-08'and dt>=date_sub('2022-06-08',recent_days-1)
    group by category1_id, category1_name, category2_id, category2_name, category3_id, category3_name, recent_days
) tm;


-- 【表7: ads_sku_cart_num_top3_by_cate 各品类商品购物车存量Top3】
-- 记载数据：每个三级品类下，当前购物车中加购件数最多的前3名商品及排名。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_sku_cart_num_top3_by_cate (
    `dt` STRING, `category1_id` STRING, `category1_name` STRING, `category2_id` STRING, `category2_name` STRING,
    `category3_id` STRING, `category3_name` STRING, `sku_id` STRING, `sku_name` STRING, `cart_num` BIGINT, `rk` BIGINT
) COMMENT '各品类商品购物车存量Top3' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_sku_cart_num_top3_by_cate/';

insert overwrite table ads.ads_sku_cart_num_top3_by_cate
select * from ads.ads_sku_cart_num_top3_by_cate
union
select '2022-06-08',category1_id,category1_name,category2_id,category2_name,category3_id, category3_name,sku_id,sku_name,sum,rn
from(
    select '2022-06-08',sk.category1_id,sk.category1_name,sk.category2_id,sk.category2_name,sk.category3_id, sk.category3_name,c.sku_id,c.sku_name,c.sum,
           row_number() over (partition by sk.category1_id,category2_id,category3_id order by c.sum desc ) rn
    from(select sku_id,sku_name,sum(sku_num) as sum from dwd.dwd_trade_cart_full where dt='2022-06-08' group by sku_id, sku_name) c
    left join (select id,category1_id,category1_name,category2_id,category2_name, category3_id,category3_name from dim.dim_sku_full1 where dt='2022-06-08') sk
    on c.sku_id=sk.id
) tmp where rn<4;


-- 【表8: ads_sku_favor_count_top3_by_tm 各品牌商品收藏次数Top3】
-- 记载数据：每个品牌下，被收藏次数最多的前3名商品及排名。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_sku_favor_count_top3_by_tm (
    `dt` STRING, `tm_id` STRING, `tm_name` STRING, `sku_id` STRING, `sku_name` STRING, `favor_count` BIGINT, `rk` BIGINT
) COMMENT '各品牌商品收藏次数Top3' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_sku_favor_count_top3_by_tm/';

insert overwrite table ads.ads_sku_favor_count_top3_by_tm
select '2022-06-08',tm_id,tm_name,sku_id,sku_name,fc,rn
from (
    select tm_id,tm_name,sku_id,sku_name,sum(favour_count) fc,
           row_number() over (partition by tm_id order by sum(favour_count) desc ) rn
    from dws.dws_interaction_sku_favour_1d where dt='2022-06-08' group by tm_id, tm_name, sku_id, sku_name
) tmp where rn<4;


-- 【表9: ads_order_to_pay_interval_avg 下单到支付时间间隔平均值统计】
-- 记载数据：每日订单从下单到支付成功平均花费的秒数。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_order_to_pay_interval_avg (
    `dt` STRING, `order_to_pay_interval_avg` BIGINT
) COMMENT '下单到支付时间间隔平均值统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_order_to_pay_interval_avg/';

insert overwrite table ads.ads_order_to_pay_interval_avg
select * from ads.ads_order_to_pay_interval_avg
union
select '2022-06-08',avg(avg1)
from (
    select '2022-06-08',avg(to_unix_timestamp(callback_time)-to_unix_timestamp(order_time)) avg1
    from dwd.dwd_trade_trade_flow_acc where dt='2022-06-08'
    union
    select '2022-06-08',avg(to_unix_timestamp(callback_time)-to_unix_timestamp(order_time))
    from dwd.dwd_trade_trade_flow_acc
    where dt='9999-12-31' and to_unix_timestamp(callback_time)-to_unix_timestamp(order_time)>0 and order_date='2022-06-08'
) tmp;


-- 【表10: ads_order_by_province 各省份交易统计】
-- 记载数据：各省份在近1/7/30天的订单数及总金额。
CREATE EXTERNAL TABLE IF NOT EXISTS ads.ads_order_by_province (
    `dt` STRING, `recent_days` BIGINT, `province_id` STRING, `province_name` STRING, `area_code` STRING,
    `iso_code` STRING, `iso_code_3166_2` STRING, `order_count` BIGINT, `order_total_amount` DECIMAL(16, 2)
) COMMENT '各省份交易统计' ROW FORMAT DELIMITED FIELDS TERMINATED BY '\t' LOCATION '/warehouse/gmall/ads/ads_order_by_province/';

insert overwrite table ads.ads_order_by_province
select * from ads.ads_order_by_province
union
select '2022
