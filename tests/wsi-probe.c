// Single-window foreign consumer for the CPU and GPU tests. No Wayland dispatch.
#define VK_USE_PLATFORM_WAYLAND_KHR
#include <vulkan/vulkan.h>
#include <stdio.h>

static VkInstance instance;
static VkSurfaceKHR surface;
static VkPhysicalDevice physical;
static VkDevice device;
static VkQueue queue;
static VkCommandPool pool;
static VkCommandBuffer cmd;
static VkFence acquired;
static VkSwapchainKHR chain;
static VkExtent2D extent;

#define CHECK(call) do { VkResult result = (call); if (result != VK_SUCCESS) { \
    fprintf(stderr, "%s returned %d\n", #call, result); return -1; } } while (0)

// Require a single graphics/present family. Never silently select software
// in the hardware test or a physical GPU in the reference test.
static int select_device(int hardware, uint32_t *family) {
    VkPhysicalDevice devices[32];
    uint32_t count = 32;
    CHECK(vkEnumeratePhysicalDevices(instance, &count, devices));
    for (uint32_t i = 0; i < count; ++i) {
        VkPhysicalDeviceProperties props;
        vkGetPhysicalDeviceProperties(devices[i], &props);
        if (hardware) {
            if (props.deviceType != VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU &&
                props.deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) continue;
        } else if (props.deviceType != VK_PHYSICAL_DEVICE_TYPE_CPU) continue;

        VkQueueFamilyProperties families[32];
        uint32_t n = 32;
        vkGetPhysicalDeviceQueueFamilyProperties(devices[i], &n, families);
        for (uint32_t j = 0; j < n; ++j) {
            if (!(families[j].queueFlags & VK_QUEUE_GRAPHICS_BIT)) continue;
            VkBool32 supported;
            CHECK(vkGetPhysicalDeviceSurfaceSupportKHR(devices[i], j, surface, &supported));
            if (!supported) continue;
            physical = devices[i];
            *family = j;
            fprintf(stderr, "Vulkan %s: %s (family %u)\n", hardware ? "GPU" : "CPU", props.deviceName, j);
            return 0;
        }
    }
    fprintf(stderr, "No %s Vulkan device with Wayland presentation support\n", hardware ? "hardware" : "CPU");
    return -1;
}

static int init(struct wl_display *display, struct wl_surface *window, int hardware) {
    const char *extensions[] = {VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_WAYLAND_SURFACE_EXTENSION_NAME};
    VkInstanceCreateInfo info = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        .enabledExtensionCount = 2, .ppEnabledExtensionNames = extensions};
    CHECK(vkCreateInstance(&info, NULL, &instance));
    VkWaylandSurfaceCreateInfoKHR wayland = {.sType = VK_STRUCTURE_TYPE_WAYLAND_SURFACE_CREATE_INFO_KHR,
        .display = display, .surface = window};
    CHECK(vkCreateWaylandSurfaceKHR(instance, &wayland, NULL, &surface));
    uint32_t family;
    if (select_device(hardware, &family)) return -1;
    float priority = 1;
    VkDeviceQueueCreateInfo q = {.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
        .queueFamilyIndex = family, .queueCount = 1, .pQueuePriorities = &priority};
    const char *swap = VK_KHR_SWAPCHAIN_EXTENSION_NAME;
    VkDeviceCreateInfo d = {.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
        .queueCreateInfoCount = 1, .pQueueCreateInfos = &q,
        .enabledExtensionCount = 1, .ppEnabledExtensionNames = &swap};
    CHECK(vkCreateDevice(physical, &d, NULL, &device));
    vkGetDeviceQueue(device, family, 0, &queue);
    VkCommandPoolCreateInfo p = {.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
        .queueFamilyIndex = family, .flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT};
    CHECK(vkCreateCommandPool(device, &p, NULL, &pool));
    VkCommandBufferAllocateInfo a = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
        .commandPool = pool, .commandBufferCount = 1};
    CHECK(vkAllocateCommandBuffers(device, &a, &cmd));
    VkFenceCreateInfo f = {.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
    CHECK(vkCreateFence(device, &f, NULL, &acquired));
    return 0;
}

static int resize(VkExtent2D size) {
    VkSurfaceCapabilitiesKHR caps;
    CHECK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physical, surface, &caps));
    VkSurfaceFormatKHR formats[64];
    uint32_t n = 64;
    CHECK(vkGetPhysicalDeviceSurfaceFormatsKHR(physical, surface, &n, formats));
    uint32_t i = 0;
    while (i < n && formats[i].format != VK_FORMAT_B8G8R8A8_UNORM) i++;
    if (i == n || !(caps.supportedUsageFlags & VK_IMAGE_USAGE_TRANSFER_DST_BIT)) return -1;
    if (!(caps.supportedCompositeAlpha & VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR) ||
        size.width < caps.minImageExtent.width || size.width > caps.maxImageExtent.width ||
        size.height < caps.minImageExtent.height || size.height > caps.maxImageExtent.height) return -1;
    VkSwapchainCreateInfoKHR s = {.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
        .surface = surface, .minImageCount = caps.minImageCount, .imageFormat = formats[i].format,
        .imageColorSpace = formats[i].colorSpace, .imageExtent = size, .imageArrayLayers = 1,
        .imageUsage = VK_IMAGE_USAGE_TRANSFER_DST_BIT, .preTransform = caps.currentTransform,
        .compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, .presentMode = VK_PRESENT_MODE_FIFO_KHR,
        .clipped = VK_TRUE, .oldSwapchain = chain};
    VkSwapchainKHR next;
    CHECK(vkCreateSwapchainKHR(device, &s, NULL, &next));
    vkDestroySwapchainKHR(device, chain, NULL);
    chain = next;
    extent = size;
    fprintf(stderr, "swapchain %ux%u\n", size.width, size.height);
    return 0;
}

int probe_present(struct wl_display *display, struct wl_surface *window, int width, int height, unsigned blue, int hardware) {
    if (!instance && init(display, window, hardware)) return -1;
    VkExtent2D size = {width, height};
    if ((extent.width != size.width || extent.height != size.height) && resize(size)) return -1;
    VkImage images[16];
    uint32_t count = 16, index;
    CHECK(vkGetSwapchainImagesKHR(device, chain, &count, images));
    CHECK(vkAcquireNextImageKHR(device, chain, 2000000000, VK_NULL_HANDLE, acquired, &index));
    CHECK(vkWaitForFences(device, 1, &acquired, VK_TRUE, 2000000000));
    CHECK(vkResetFences(device, 1, &acquired));
    VkCommandBufferBeginInfo begin = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
    CHECK(vkBeginCommandBuffer(cmd, &begin));
    VkImageMemoryBarrier b = {.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER,
        .srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED, .dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
        .image = images[index], .subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1},
        .newLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, .dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT};
    vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT,
        0, 0, NULL, 0, NULL, 1, &b);
    VkClearColorValue color = {.float32 = {240.f/255, 0, blue/255.f, 1}};
    vkCmdClearColorImage(cmd, b.image, b.newLayout, &color, 1, &b.subresourceRange);
    b.oldLayout = b.newLayout;
    b.newLayout = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
    b.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
    b.dstAccessMask = 0;
    vkCmdPipelineBarrier(cmd, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT,
        0, 0, NULL, 0, NULL, 1, &b);
    CHECK(vkEndCommandBuffer(cmd));
    VkSubmitInfo submit = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cmd};
    CHECK(vkQueueSubmit(queue, 1, &submit, VK_NULL_HANDLE));
    // Deliberately serialize these short correctness tests.
    CHECK(vkQueueWaitIdle(queue));
    VkPresentInfoKHR present = {.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
        .swapchainCount = 1, .pSwapchains = &chain, .pImageIndices = &index};
    CHECK(vkQueuePresentKHR(queue, &present));
    CHECK(vkQueueWaitIdle(queue));
    return 0;
}

void probe_close(void) {
    if (device) {
        vkDeviceWaitIdle(device);
        vkDestroySwapchainKHR(device, chain, NULL);
        vkDestroyFence(device, acquired, NULL);
        vkDestroyCommandPool(device, pool, NULL);
        vkDestroyDevice(device, NULL);
    }
    if (surface) vkDestroySurfaceKHR(instance, surface, NULL);
    if (instance) vkDestroyInstance(instance, NULL);
}
