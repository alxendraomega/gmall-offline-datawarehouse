-- =========================================================================
-- 汇总层 (DWS层)：按主题（用户、商品、省份等）进行轻度聚合
-- =========================================================================

-- =================【1. 交易域】=================

-- 【表1: dws_trade_user_sku_order_1d 用户商品粒度订单一日汇总表】
-- 记载数据：每天、每个用户、对每个SKU的下单次数、件数、各项金额。
CREATE TABLE IF NOT EXISTS dws.dws_trade_user_sku_order_1d (
    user_id STRING COMMENT '用户ID', sku_id STRING COMMENT '商品SKU ID', sku_name STRING COMMENT '商品名称',
    category1_id STRING COMMENT '一级品类ID', category1_name STRING COMMENT '一级品类名称',
    category2_id STRING COMMENT '二级品类ID', category2_name STRING COMMENT '二级品类名称',
    category3_id STRING COMMENT '三级品类ID', category3_name STRING COMMENT '三级品类名称',
    tm_id STRING COMMENT '品牌ID', tm_name STRING COMMENT '品牌名称',
    order_count_1d BIGINT COMMENT '下单次数', order_num_1d BIGINT COMMENT '下单件数',
    order_original_amount_1d DECIMAL(16,2) COMMENT '原始金额', activity_reduce_amount_1d DECIMAL(16,2) COMMENT '活动减免',
    coupon_reduce_amount_1d DECIMAL(16,2) COMMENT '优惠券减免', order_total_amount_1d DECIMAL(16,2) COMMENT '最终下单总金额'
) COMMENT '交易域用户商品粒度订单最近一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_trade_user_sku_order_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_trade_user_sku_order_1d partition(dt)
select
    agg.user_id, agg.sku_id, sku.sku_name, sku.category1_id, sku.category1_name, sku.category2_id, sku.category2_name,
    sku.category3_id, sku.category3_name, sku.tm_id, sku.tm_name,
    agg.order_count_1d, agg.order_num_1d, agg.order_original_amount_1d, agg.activity_reduce_amount_1d, agg.coupon_reduce_amount_1d, agg.order_total_amount_1d,
    agg.dt
from (
    select user_id, sku_id, count(order_id) as order_count_1d, sum(sku_num) as order_num_1d,
           sum(split_total_amount + split_activity_amount + split_coupon_amount) as order_original_amount_1d,
           sum(split_activity_amount) as activity_reduce_amount_1d, sum(split_coupon_amount) as coupon_reduce_amount_1d,
           sum(split_total_amount) as order_total_amount_1d, dt
    from dwd.dwd_trade_order_detail_inc where dt <= '2022-06-09' group by user_id, sku_id, dt
) agg
left join (
    select id, sku_name, category1_id, category1_name, category2_id, category2_name, category3_id, category3_name, tm_id, tm_name
    from dim.dim_sku_full1 where dt='2022-06-08'
) sku on agg.sku_id = sku.id;


-- 【表2: dws_trade_user_sku_order_nd 用户商品粒度订单最近N日汇总表】
-- 记载数据：每个用户+商品在近 7 天、近 30 天的累计下单指标。
CREATE TABLE IF NOT EXISTS dws.dws_trade_user_sku_order_nd (
    user_id STRING, sku_id STRING, sku_name STRING,
    category1_id STRING, category1_name STRING, category2_id STRING, category2_name STRING,
    category3_id STRING, category3_name STRING, tm_id STRING, tm_name STRING,
    order_count_7d BIGINT, order_num_7d BIGINT, order_original_amount_7d DECIMAL(16,2),
    activity_reduce_amount_7d DECIMAL(16,2), coupon_reduce_amount_7d DECIMAL(16,2), order_total_amount_7d DECIMAL(16,2),
    order_count_30d BIGINT, order_num_30d BIGINT, order_original_amount_30d DECIMAL(16,2),
    activity_reduce_amount_30d DECIMAL(16,2), coupon_reduce_amount_30d DECIMAL(16,2), order_total_amount_30d DECIMAL(16,2)
) COMMENT '交易域用户商品粒度订单最近N日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_trade_user_sku_order_nd/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_trade_user_sku_order_nd partition(dt='2022-06-09')
select
    m.user_id, m.sku_id, sku.sku_name, sku.category1_id, sku.category1_name, sku.category2_id, sku.category2_name,
    sku.category3_id, sku.category3_name, sku.tm_id, sku.tm_name,
    m.order_count_7d, m.order_num_7d, m.order_original_amount_7d, m.activity_reduce_amount_7d, m.coupon_reduce_amount_7d, m.order_total_amount_7d,
    m.order_count_30d, m.order_num_30d, m.order_original_amount_30d, m.activity_reduce_amount_30d, m.coupon_reduce_amount_30d, m.order_total_amount_30d
from (
    select nvl(a.user_id, b.user_id) as user_id, nvl(a.sku_id, b.sku_id) as sku_id,
        a.order_count_7d, a.order_num_7d, a.order_original_amount_7d, a.activity_reduce_amount_7d, a.coupon_reduce_amount_7d, a.order_total_amount_7d,
        b.order_count_30d, b.order_num_30d, b.order_original_amount_30d, b.activity_reduce_amount_30d, b.coupon_reduce_amount_30d, b.order_total_amount_30d
    from (
        select user_id, sku_id, sum(order_count_1d) as order_count_7d, sum(order_num_1d) as order_num_7d,
               sum(order_original_amount_1d) as order_original_amount_7d, sum(activity_reduce_amount_1d) as activity_reduce_amount_7d,
               sum(coupon_reduce_amount_1d) as coupon_reduce_amount_7d, sum(order_total_amount_1d) as order_total_amount_7d
        from dws.dws_trade_user_sku_order_1d where dt >= date_sub('2022-06-09', 6) and dt <= '2022-06-09' group by user_id, sku_id
    ) a
    full outer join (
        select user_id, sku_id, sum(order_count_1d) as order_count_30d, sum(order_num_1d) as order_num_30d,
               sum(order_original_amount_1d) as order_original_amount_30d, sum(activity_reduce_amount_1d) as activity_reduce_amount_30d,
               sum(coupon_reduce_amount_1d) as coupon_reduce_amount_30d, sum(order_total_amount_1d) as order_total_amount_30d
        from dws.dws_trade_user_sku_order_1d where dt >= date_sub('2022-06-09', 29) and dt <= '2022-06-09' group by user_id, sku_id
    ) b on a.user_id = b.user_id and a.sku_id = b.sku_id
) m
left join (
    select id, sku_name, category1_id, category1_name, category2_id, category2_name, category3_id, category3_name, tm_id, tm_name
    from dim.dim_sku_full1 where dt='2022-06-08'
) sku on m.sku_id = sku.id;


-- 【表3: dws_trade_user_order_1d 用户粒度订单一日汇总表】
-- 记载数据：每天、每个用户的去重订单数、商品件数、商品种类数及各项金额。
CREATE TABLE IF NOT EXISTS dws.dws_trade_user_order_1d (
    user_id STRING, order_count BIGINT, sku_num BIGINT, sku_count BIGINT,
    total_amount DECIMAL(16,2), activity_amount DECIMAL(16,2), coupon_amount DECIMAL(16,2)
) COMMENT '交易域用户粒度订单一日汇总表'
PARTITIONED BY (dt STRING) STORED AS PARQUET;

insert overwrite table dws.dws_trade_user_order_1d partition(dt)
select
    user_id, count(distinct order_id) as order_count, sum(sku_num) as sku_num, count(distinct sku_id) as sku_count,
    sum(split_total_amount) as total_amount, sum(split_activity_amount) as activity_amount, sum(split_coupon_amount) as coupon_amount, dt
from dwd.dwd_trade_order_detail_inc where dt <= '2022-06-09' group by user_id, dt;


-- 【表4: dws_trade_user_cart_1d 用户粒度加购一日汇总表】
-- 记载数据：每天、每个用户的加购次数和加购商品件数（按净增减量计算）。
CREATE TABLE IF NOT EXISTS dws.dws_trade_user_cart_1d (
    user_id STRING, cart_count BIGINT, cart_num BIGINT
) COMMENT '交易域用户粒度加购一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_trade_user_cart_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_trade_user_cart_1d partition(dt)
select user_id, count(id) as cart_count, sum(sku_num) as cart_num, dt
from dwd.dwd_trade_cart_inc where dt <= '2022-06-09' group by user_id, dt;


-- 【表5: dws_trade_user_payment_1d 用户粒度支付一日汇总表】
-- 记载数据：每天、每个用户的支付订单数、支付件数、支付金额及优惠。
CREATE TABLE IF NOT EXISTS dws.dws_trade_user_payment_1d (
    user_id STRING, payment_count BIGINT, payment_num BIGINT,
    payment_total_amount DECIMAL(16,2), payment_activity_amount DECIMAL(16,2), payment_coupon_amount DECIMAL(16,2)
) COMMENT '交易域用户粒度支付一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_trade_user_payment_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_trade_user_payment_1d partition(dt)
select
    user_id, count(distinct order_id) as payment_count, sum(sku_num) as payment_num,
    sum(split_total_amount) as payment_total_amount, sum(split_activity_amount) as payment_activity_amount,
    sum(split_coupon_amount) as payment_coupon_amount, dt
from dwd.dwd_trade_pay_detail_suc_inc where dt <= '2022-06-09' group by user_id, dt;


-- 【表6: dws_trade_province_order_1d 省份粒度订单一日汇总表】
-- 记载数据：每天、每个省份的订单数、件数、下单人数及各项金额。
CREATE TABLE IF NOT EXISTS dws.dws_trade_province_order_1d (
    province_id STRING, province_name STRING, area_code STRING, iso_code STRING, iso_3166_2 STRING,
    region_id STRING, region_name STRING,
    order_count BIGINT, order_num BIGINT, order_user_count BIGINT,
    order_total_amount DECIMAL(16,2), order_activity_amount DECIMAL(16,2), order_coupon_amount DECIMAL(16,2)
) COMMENT '交易域省份粒度订单一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_trade_province_order_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_trade_province_order_1d partition(dt)
select
    agg.province_id, prov.province_name, prov.area_code, prov.iso_code, prov.iso_3166_2, prov.region_id, prov.region_name,
    agg.order_count, agg.order_num, agg.order_user_count, agg.order_total_amount, agg.order_activity_amount, agg.order_coupon_amount, agg.dt
from (
    select province_id, count(distinct order_id) as order_count, sum(sku_num) as order_num, count(distinct user_id) as order_user_count,
           sum(split_total_amount) as order_total_amount, sum(split_activity_amount) as order_activity_amount, sum(split_coupon_amount) as order_coupon_amount, dt
    from dwd.dwd_trade_order_detail_inc where dt <= '2022-06-09' group by province_id, dt
) agg
left join (
    select id, province_name, area_code, iso_code, iso_3166_2, region_id, region_name from dim.dim_province_full where dt = '2022-06-08'
) prov on agg.province_id = prov.id;


-- =================【2. 工具/互动/流量域】=================

-- 【表7: dws_tool_user_coupon_used_1d 用户优惠券使用一日汇总表】
-- 记载数据：每天、每个用户使用各优惠券的次数及优惠券属性。
CREATE TABLE IF NOT EXISTS dws.dws_tool_user_coupon_used_1d (
    user_id STRING, coupon_id STRING, coupon_name STRING, coupon_type_code STRING,
    coupon_type_name STRING, benefit_rule STRING, used_count BIGINT
) COMMENT '工具域用户优惠券粒度使用一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_tool_user_coupon_used_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_tool_user_coupon_used_1d partition(dt)
select
    agg.user_id, agg.coupon_id, dim.coupon_name, dim.coupon_type_code, dim.coupon_type_name, dim.benefit_rule, agg.used_count, agg.dt
from (
    select user_id, coupon_id, count(id) as used_count, dt
    from dwd.dwd_tool_coupon_used_inc where dt <= '2022-06-09' group by user_id, coupon_id, dt
) agg
left join (
    select id, coupon_name, coupon_type_code, coupon_type_name, benefit_rule from dim.dim_coupon_full where dt = '2022-06-08'
) dim on agg.coupon_id = dim.id;


-- 【表8: dws_interaction_sku_favour_1d 商品粒度收藏一日汇总表】
-- 记载数据：每天、每个商品的被收藏次数和被收藏人数。
CREATE TABLE IF NOT EXISTS dws.dws_interaction_sku_favour_1d (
    sku_id STRING, sku_name STRING, category1_id STRING, category1_name STRING,
    category2_id STRING, category2_name STRING, category3_id STRING, category3_name STRING,
    tm_id STRING, tm_name STRING, favour_count BIGINT, favour_user_count BIGINT
) COMMENT '互动域商品粒度收藏一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_interaction_sku_favour_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_interaction_sku_favour_1d partition(dt)
select
    agg.sku_id, sku.sku_name, sku.category1_id, sku.category1_name, sku.category2_id, sku.category2_name,
    sku.category3_id, sku.category3_name, sku.tm_id, sku.tm_name, agg.favour_count, agg.favour_user_count, agg.dt
from (
    select sku_id, count(id) as favour_count, count(distinct user_id) as favour_user_count, dt
    from dwd.dwd_interaction_favour_inc where dt <= '2022-06-09' and is_cancel = '0' group by sku_id, dt
) agg
left join (
    select id, sku_name, category1_id, category1_name, category2_id, category2_name, category3_id, category3_name, tm_id, tm_name
    from dim.dim_sku_full1 where dt = '2022-06-08'
) sku on agg.sku_id = sku.id;


-- 【表9: dws_traffic_session_page_view_1d 会话粒度页面浏览一日汇总表】
-- 记载数据：每天、每个会话(Session)的浏览页面数和总停留时长。
CREATE TABLE IF NOT EXISTS dws.dws_traffic_session_page_view_1d (
    sid STRING, mid STRING, os STRING, model STRING, version_code STRING, channel STRING, brand STRING,
    page_count BIGINT, during_time BIGINT
) COMMENT '流量域会话粒度页面浏览一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_traffic_session_page_view_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_traffic_session_page_view_1d partition(dt)
select
    sid, mid, os, model, vc, channel, brand,
    count(page_id) as page_count, sum(during_time) as during_time, dt
from dwd.dwd_traffic_page_view_inc where dt <= '2022-06-09'
group by sid, mid, os, model, vc, channel, brand, dt;


-- 【表10: dws_traffic_visitor_page_view_1d 访客粒度页面浏览一日汇总表】
-- 记载数据：每天、每个设备访客(Mid)在每个页面(Page_id)的浏览次数和停留时长。
CREATE TABLE IF NOT EXISTS dws.dws_traffic_visitor_page_view_1d (
    mid STRING, page_id STRING, os STRING, model STRING, brand STRING,
    page_count BIGINT, during_time BIGINT
) COMMENT '流量域访客(设备)粒度页面浏览一日汇总表'
PARTITIONED BY (dt STRING) STORED AS ORC
LOCATION '/warehouse/gmall/dws/dws_traffic_visitor_page_view_1d/' TBLPROPERTIES ('orc.compress'='snappy');

insert overwrite table dws.dws_traffic_visitor_page_view_1d partition(dt)
select
    mid, page_id, max(os) as os, max(model) as model, max(brand) as brand,
    count(page_id) as page_count, sum(during_time) as during_time, dt
from dwd.dwd_traffic_page_view_inc where dt <= '2022-06-09' and page_id is not null
group by mid, page_id, dt;
