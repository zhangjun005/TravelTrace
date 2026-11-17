<script setup lang="ts">
import { ref } from 'vue'
import { Button as AButton } from '@arco-design/web-vue'
import '@arco-design/web-vue/es/button/style/css.js'

const status = ref('尚未检查')
const loading = ref(false)

async function checkHealth() {
  loading.value = true
  try {
    const response = await fetch('/api/health')
    if (!response.ok) throw new Error('Health request failed')
    const body: unknown = await response.json()
    if (typeof body !== 'object' || body === null || !('status' in body) || body.status !== 'ok') {
      throw new Error('Unexpected health response')
    }
    status.value = 'API 连接正常'
  } catch {
    status.value = '连接失败，请检查 API 是否启动'
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <main>
    <h1>TravelTrace</h1>
    <p>旅游行程与咨询平台</p>
    <a-button type="primary" :loading="loading" @click="checkHealth">检查 API 连接</a-button>
    <p role="status">{{ status }}</p>
  </main>
</template>

<style>
body {
  margin: 0;
  color: #1d2939;
  background: #f7f8fa;
  font-family: 'Source Sans 3', 'Microsoft YaHei', sans-serif;
}
main {
  max-width: 720px;
  margin: 12vh auto;
  padding: 32px;
}
</style>
