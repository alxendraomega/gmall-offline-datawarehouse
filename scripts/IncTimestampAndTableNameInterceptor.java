package com.atguigu.gmall.flume.interceptor;

import com.alibaba.fastjson.JSONObject;
import org.apache.flume.Context;
import org.apache.flume.Event;
import org.apache.flume.interceptor.Interceptor;

import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.List;
import java.util.Map;

public class IncTimestampAndTableNameInterceptor implements Interceptor {

    @Override
    public void initialize() {
        // 初始化方法，留空即可
    }

    @Override
    public Event intercept(Event event) {
        try {
            // 1. 获取事件头和数据体
            Map<String, String> headers = event.getHeaders();
            String log = new String(event.getBody(), StandardCharsets.UTF_8);

            // 2. 解析 JSON 数据 (Maxwell 格式)
            JSONObject jsonObject = JSONObject.parseObject(log);

            // 3. 获取表名 (例如: user_info, order_info)
            String tableName = jsonObject.getString("table");

            // 4. 获取时间戳并转换为格式化日期
            Long ts = jsonObject.getLong("ts");
            String dateStr = null;
            if (ts != null) {
                // 注意：Maxwell 的 ts 是 10 位秒级，必须乘以 1000 转成毫秒
                dateStr = new SimpleDateFormat("yyyy-MM-dd").format(new Date(ts * 1000));
            } else {
                // 防止数据中没有 ts 导致空指针，给个默认当天时间
                dateStr = new SimpleDateFormat("yyyy-MM-dd").format(new Date());
            }

            // 5. 将解析好的变量放入 Header，供 HDFS Sink 拼接路径使用
            if (tableName != null && dateStr != null) {
                headers.put("tableName", tableName);
                headers.put("dateStr", dateStr);
            }

            // (可选) 打印验证，正式环境可以去提掉。如果用 System.err，终端会显示红色
            // System.err.println("==== 拦截器生效 ==== 表名:" + tableName + ", 日期:" + dateStr);

        } catch (Exception e) {
            // 捕获异常，防止因为个别脏数据导致整个 Flume 线程崩溃
            System.err.println("拦截器解析数据异常: " + e.getMessage());
        }

        return event;
    }

    @Override
    public List<Event> intercept(List<Event> events) {
        // 批量处理
        for (Event event : events) {
            intercept(event);
        }
        return events;
    }

    @Override
    public void close() {
        // 关闭资源，留空即可
    }

    /**
     * Builder 内部类，Flume 必须通过这个类来实例化拦截器
     */
    public static class Builder implements Interceptor.Builder {
        @Override
        public Interceptor build() {
            return new IncTimestampAndTableNameInterceptor();
        }

        @Override
        public void configure(Context context) {
            // 如果以后需要从 .conf 文件中读取参数，可以写在这里
        }
    }
}
